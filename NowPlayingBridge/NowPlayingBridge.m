// Streams system media state as JSON lines on stdout and accepts commands on
// stdin. Loaded into /usr/bin/perl, because macOS only answers media queries
// from processes that belong to the system. Exits when stdin closes, so it can
// never outlive the app that started it.

#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <objc/message.h>

typedef void (*RegisterFunction)(dispatch_queue_t);
typedef void (*GetInfoFunction)(dispatch_queue_t, void (^)(CFDictionaryRef));
typedef void (*GetPlayingFunction)(dispatch_queue_t, void (^)(Boolean));
typedef void (*GetPIDFunction)(dispatch_queue_t, void (^)(int));
typedef void (*GetPlayersFunction)(dispatch_queue_t, void (^)(NSArray *));
typedef id (*GetOriginFunction)(void);
typedef Boolean (*SendCommandFunction)(int, CFDictionaryRef);
typedef void (*SetElapsedFunction)(double);

static GetInfoFunction getInfo;
static GetPlayingFunction getPlaying;
static GetPIDFunction getPID;
static SendCommandFunction sendCommand;
static SetElapsedFunction setElapsed;
static GetPlayersFunction getPlayers;
static GetOriginFunction getOrigin;
/// The cover last sent for each player.
static NSMutableDictionary<NSString *, NSString *> *sentArtwork;
static BOOL updatePending;
/// Counts the rounds of questions, as answers to an older one may come last.
static NSUInteger lastAsked, lastPublished;

static void writeLine(NSDictionary *object) {
    NSData *json = [NSJSONSerialization dataWithJSONObject:object options:0 error:nil];
    if (!json) return;
    fwrite(json.bytes, 1, json.length, stdout);
    fputc('\n', stdout);
    fflush(stdout);
}

static id valueFor(NSDictionary *info, NSString *key) {
    return info[[@"kMRMediaRemoteNowPlayingInfo" stringByAppendingString:key]];
}

/// Turns what the system knows about a player into one entry, or nil if it
/// has nothing to show.
static NSDictionary *entry(NSString *identifier, NSDictionary *info, NSData *artwork, BOOL isPlaying, int pid) {
    NSMutableDictionary *line = [NSMutableDictionary dictionary];
    NSString *title = valueFor(info, @"Title");
    if (![title isKindOfClass:NSString.class] || title.length == 0) return nil;
    line[@"id"] = identifier;
    line[@"title"] = title;
    line[@"isPlaying"] = @(isPlaying);
    if (pid > 0) line[@"pid"] = @(pid);
    for (NSArray *pair in @[ @[ @"artist", @"Artist" ], @[ @"album", @"Album" ] ]) {
        id value = valueFor(info, pair[1]);
        if ([value isKindOfClass:NSString.class]) line[pair[0]] = value;
    }
    for (NSArray *pair in @[ @[ @"duration", @"Duration" ], @[ @"elapsed", @"ElapsedTime" ], @[ @"rate", @"PlaybackRate" ] ]) {
        id value = valueFor(info, pair[1]);
        if ([value isKindOfClass:NSNumber.class] && isfinite([value doubleValue])) line[pair[0]] = value;
    }
    id timestamp = valueFor(info, @"Timestamp");
    if ([timestamp isKindOfClass:NSDate.class]) line[@"timestamp"] = @([timestamp timeIntervalSinceReferenceDate]);

    // Artwork is large, so it is sent once per track. The app drops it when
    // the track changes, so it is sent again if the track comes back.
    NSString *track = [NSString stringWithFormat:@"%@|%@|%@|", title, line[@"artist"], line[@"album"]];
    if (![sentArtwork[identifier] hasPrefix:track]) sentArtwork[identifier] = nil;
    if ([artwork isKindOfClass:NSData.class] && artwork.length > 0) {
        NSString *key = [track stringByAppendingFormat:@"%lu", (unsigned long)artwork.length];
        if (![key isEqualToString:sentArtwork[identifier]]) {
            sentArtwork[identifier] = key;
            line[@"artwork"] = [artwork base64EncodedStringWithOptions:0];
        }
    }
    return line;
}

static void publish(NSArray<NSDictionary *> *players) {
    NSArray *live = [players valueForKey:@"id"];
    for (NSString *identifier in sentArtwork.allKeys) {
        if (![live containsObject:identifier]) sentArtwork[identifier] = nil;
    }
    writeLine(@{ @"players" : players });
}

/// The player that system-wide commands reach, for systems that do not list
/// the others.
static void publishCurrent(void) {
    dispatch_queue_t queue = dispatch_get_main_queue();
    getInfo(queue, ^(CFDictionaryRef raw) {
        NSDictionary *info = [(__bridge NSDictionary *)raw copy] ?: @{};
        getPlaying(queue, ^(Boolean isPlaying) {
            getPID(queue, ^(int pid) {
                NSMutableDictionary *line = [entry(@"current", info, valueFor(info, @"ArtworkData"), isPlaying, pid) mutableCopy];
                line[@"isCurrent"] = @YES;
                publish(line ? @[ line ] : @[]);
            });
        });
    });
}

static id makeRequest(id client) {
    Class pathClass = NSClassFromString(@"MRPlayerPath"), requestClass = NSClassFromString(@"MRNowPlayingRequest");
    SEL initPath = NSSelectorFromString(@"initWithOrigin:client:player:"), initRequest = NSSelectorFromString(@"initWithPlayerPath:");
    if (!getOrigin || ![pathClass instancesRespondToSelector:initPath] || ![requestClass instancesRespondToSelector:initRequest]) return nil;
    for (NSString *name in @[
        @"requestNowPlayingInfoOnQueue:completion:", @"requestIsPlayingOnQueue:completion:", @"requestNowPlayingItemArtworkOnQueue:completion:",
    ]) {
        if (![requestClass instancesRespondToSelector:NSSelectorFromString(name)]) return nil;
    }
    id path = ((id (*)(id, SEL, id, id, id))objc_msgSend)([pathClass alloc], initPath, getOrigin(), client, nil);
    return path ? ((id (*)(id, SEL, id))objc_msgSend)([requestClass alloc], initRequest, path) : nil;
}

static void ask(id request, NSString *selector, id completion) {
    ((void (*)(id, SEL, dispatch_queue_t, id))objc_msgSend)(
        request, NSSelectorFromString(selector), dispatch_get_main_queue(), completion
    );
}

static NSString *text(id object, NSString *key) {
    if (![object respondsToSelector:NSSelectorFromString(key)]) return nil;
    id value = [object valueForKey:key];
    return [value isKindOfClass:NSString.class] && [value length] > 0 ? value : nil;
}

static void publishPlayers(NSArray *clients, int currentPID) {
    NSUInteger round = ++lastAsked;
    NSMutableArray *players = [NSMutableArray array];
    dispatch_group_t group = dispatch_group_create();
    for (id client in clients) {
        id request = makeRequest(client);
        NSString *bundle = text(client, @"bundleIdentifier");
        if (!request || !bundle) return publishCurrent();
        int pid = [[client valueForKey:@"processIdentifier"] intValue];
        NSMutableDictionary *answer = [NSMutableDictionary dictionary];
        answer[@"id"] = [NSString stringWithFormat:@"%@:%d", bundle, pid];
        answer[@"pid"] = @(pid);
        // Browsers play through a helper that belongs to them.
        answer[@"bundle"] = text(client, @"parentApplicationBundleIdentifier") ?: bundle;
        [players addObject:answer];

        // Each block keeps the request alive until it answers.
        dispatch_group_enter(group);
        ask(request, @"requestNowPlayingInfoOnQueue:completion:", ^(NSDictionary *info, NSError *error) {
            if ([info isKindOfClass:NSDictionary.class]) answer[@"info"] = [info copy];
            (void)request;
            dispatch_group_leave(group);
        });
        dispatch_group_enter(group);
        ask(request, @"requestIsPlayingOnQueue:completion:", ^(BOOL isPlaying, NSError *error) {
            answer[@"isPlaying"] = @(isPlaying);
            (void)request;
            dispatch_group_leave(group);
        });
        dispatch_group_enter(group);
        ask(request, @"requestNowPlayingItemArtworkOnQueue:completion:", ^(id artwork, NSError *error) {
            if ([artwork respondsToSelector:NSSelectorFromString(@"imageData")]) answer[@"artwork"] = [artwork valueForKey:@"imageData"];
            (void)request;
            dispatch_group_leave(group);
        });
    }

    __block BOOL isDone = NO;
    void (^finish)(void) = ^{
        if (isDone || round < lastPublished) return;
        isDone = YES;
        lastPublished = round;
        NSMutableArray *lines = [NSMutableArray array];
        for (NSDictionary *answer in players) {
            NSDictionary *info = answer[@"info"] ?: @{};
            int pid = [answer[@"pid"] intValue];
            NSMutableDictionary *line = [entry(
                answer[@"id"], info, answer[@"artwork"] ?: valueFor(info, @"ArtworkData"), [answer[@"isPlaying"] boolValue], pid
            ) mutableCopy];
            if (!line) continue;
            line[@"bundle"] = answer[@"bundle"];
            // A comparison is an int in C, and would be written as 1 instead of true.
            line[@"isCurrent"] = pid == currentPID ? @YES : @NO;
            [lines addObject:line];
        }
        publish(lines);
    };
    dispatch_group_notify(group, dispatch_get_main_queue(), finish);
    // One app that hangs must not hold back the others.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), finish);
}

static void refresh(void) {
    // Track changes arrive as bursts of notifications; answer them once.
    if (updatePending) return;
    updatePending = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 50 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        updatePending = NO;
        if (!getPlayers) return publishCurrent();
        getPlayers(dispatch_get_main_queue(), ^(NSArray *clients) {
            if (clients.count == 0) return publishCurrent();
            getPID(dispatch_get_main_queue(), ^(int pid) { publishPlayers(clients, pid); });
        });
    });
}

static void perform(NSString *command, double position) {
    NSDictionary<NSString *, NSNumber *> *codes = @{ @"play" : @0, @"pause" : @1, @"toggle" : @2, @"next" : @4, @"previous" : @5 };
    NSNumber *code = codes[command];
    if (code) {
        sendCommand(code.intValue, NULL);
    } else if ([command isEqualToString:@"seek"] && isfinite(position) && position >= 0) {
        setElapsed(position);
    }
}

/// A line holds a command, the process it is for, and a position for "seek".
/// The system sends commands to whichever player is current, so one meant for
/// a player that no longer is gets dropped instead of reaching another app.
static void handle(NSString *line) {
    NSArray<NSString *> *parts = [line componentsSeparatedByString:@" "];
    if (parts.count < 2) return;
    int target = parts[1].intValue;
    double position = parts.count > 2 ? parts[2].doubleValue : NAN;
    getPID(dispatch_get_main_queue(), ^(int pid) {
        if (pid == target) perform(parts[0], position); else refresh();
    });
}

static void readCommands(void) {
    char buffer[128];
    while (fgets(buffer, sizeof buffer, stdin)) {
        NSString *line = [@(buffer) stringByTrimmingCharactersInSet:NSCharacterSet.newlineCharacterSet];
        dispatch_async(dispatch_get_main_queue(), ^{ handle(line); });
    }
    exit(0);
}

__attribute__((visibility("default"))) void mantle_now_playing_main(void) {
    @autoreleasepool {
        void *handle = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_LAZY);
        if (!handle) exit(2);
        RegisterFunction registerNotifications = (RegisterFunction)dlsym(handle, "MRMediaRemoteRegisterForNowPlayingNotifications");
        getInfo = (GetInfoFunction)dlsym(handle, "MRMediaRemoteGetNowPlayingInfo");
        getPlaying = (GetPlayingFunction)dlsym(handle, "MRMediaRemoteGetNowPlayingApplicationIsPlaying");
        getPID = (GetPIDFunction)dlsym(handle, "MRMediaRemoteGetNowPlayingApplicationPID");
        sendCommand = (SendCommandFunction)dlsym(handle, "MRMediaRemoteSendCommand");
        setElapsed = (SetElapsedFunction)dlsym(handle, "MRMediaRemoteSetElapsedTime");
        getPlayers = (GetPlayersFunction)dlsym(handle, "MRMediaRemoteGetNowPlayingClients");
        getOrigin = (GetOriginFunction)dlsym(handle, "MRMediaRemoteGetLocalOrigin");
        sentArtwork = [NSMutableDictionary dictionary];
        if (!registerNotifications || !getInfo || !getPlaying || !getPID || !sendCommand || !setElapsed) exit(3);

        registerNotifications(dispatch_get_main_queue());
        for (NSString *name in @[
            @"kMRMediaRemoteNowPlayingInfoDidChangeNotification",
            @"kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification",
            @"kMRMediaRemoteNowPlayingApplicationDidChangeNotification",
            @"kMRMediaRemoteNowPlayingApplicationDidRegister",
            @"kMRMediaRemoteNowPlayingApplicationDidUnregister",
            // The ones above leave out changes in players that are not current.
            @"kMRMediaRemotePlayerNowPlayingInfoDidChangeNotification",
            @"kMRMediaRemotePlayerIsPlayingDidChangeNotification",
            @"kMRMediaRemoteNowPlayingPlayerDidUnregister",
        ]) {
            [NSNotificationCenter.defaultCenter addObserverForName:name
                                                            object:nil
                                                             queue:nil
                                                        usingBlock:^(NSNotification *note) {
                dispatch_async(dispatch_get_main_queue(), ^{ refresh(); });
            }];
        }
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{ readCommands(); });
        refresh();
        CFRunLoopRun();
    }
}

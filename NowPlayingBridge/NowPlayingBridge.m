// Streams system media state as JSON lines on stdout and accepts commands on
// stdin. Loaded into /usr/bin/perl, because macOS only answers media queries
// from processes that belong to the system. Exits when stdin closes, so it can
// never outlive the app that started it.

#import <Foundation/Foundation.h>
#import <dlfcn.h>

typedef void (*RegisterFunction)(dispatch_queue_t);
typedef void (*GetInfoFunction)(dispatch_queue_t, void (^)(CFDictionaryRef));
typedef void (*GetPlayingFunction)(dispatch_queue_t, void (^)(Boolean));
typedef void (*GetPIDFunction)(dispatch_queue_t, void (^)(int));
typedef Boolean (*SendCommandFunction)(int, CFDictionaryRef);
typedef void (*SetElapsedFunction)(double);

static GetInfoFunction getInfo;
static GetPlayingFunction getPlaying;
static GetPIDFunction getPID;
static SendCommandFunction sendCommand;
static SetElapsedFunction setElapsed;
static NSString *lastArtworkKey;
static BOOL updatePending;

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

static void publish(NSDictionary *info, BOOL isPlaying, int pid) {
    NSMutableDictionary *line = [NSMutableDictionary dictionary];
    NSString *title = valueFor(info, @"Title");
    if (![title isKindOfClass:NSString.class] || title.length == 0) {
        lastArtworkKey = nil;
        writeLine(@{});
        return;
    }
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

    // Artwork is large, so it is sent once per track.
    NSData *artwork = valueFor(info, @"ArtworkData");
    NSString *key = [NSString stringWithFormat:@"%@|%@|%@", title, line[@"artist"], line[@"album"]];
    if ([artwork isKindOfClass:NSData.class] && artwork.length > 0) {
        NSString *artworkKey = [NSString stringWithFormat:@"%@|%lu", key, (unsigned long)artwork.length];
        if (![artworkKey isEqualToString:lastArtworkKey]) {
            lastArtworkKey = artworkKey;
            line[@"artwork"] = [artwork base64EncodedStringWithOptions:0];
        }
    }
    writeLine(line);
}

static void refresh(void) {
    // Track changes arrive as bursts of notifications; answer them once.
    if (updatePending) return;
    updatePending = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 50 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        updatePending = NO;
        getInfo(dispatch_get_main_queue(), ^(CFDictionaryRef raw) {
            NSDictionary *info = [(__bridge NSDictionary *)raw copy] ?: @{};
            getPlaying(dispatch_get_main_queue(), ^(Boolean isPlaying) {
                getPID(dispatch_get_main_queue(), ^(int pid) { publish(info, isPlaying, pid); });
            });
        });
    });
}

static void handle(NSString *command) {
    NSDictionary<NSString *, NSNumber *> *codes = @{ @"play" : @0, @"pause" : @1, @"toggle" : @2, @"next" : @4, @"previous" : @5 };
    NSNumber *code = codes[command];
    if (code) {
        sendCommand(code.intValue, NULL);
    } else if ([command hasPrefix:@"seek "]) {
        double position = [command substringFromIndex:5].doubleValue;
        if (isfinite(position) && position >= 0) setElapsed(position);
    }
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
        if (!registerNotifications || !getInfo || !getPlaying || !getPID || !sendCommand || !setElapsed) exit(3);

        registerNotifications(dispatch_get_main_queue());
        for (NSString *name in @[
            @"kMRMediaRemoteNowPlayingInfoDidChangeNotification",
            @"kMRMediaRemoteNowPlayingApplicationIsPlayingDidChangeNotification",
            @"kMRMediaRemoteNowPlayingApplicationDidChangeNotification",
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

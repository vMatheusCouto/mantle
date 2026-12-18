import Foundation
@_spi(Relay) import MantleSDK
import Security

extension ActivityRelay {
    /// The relay behind the Mach services declared in the launch agent.
    public static func forLaunchd() -> ActivityRelay {
        let hosts = NSXPCListener(machServiceName: MantleService.hostName)
        // Activities may be private, so only Mantle may receive them.
        hosts.setConnectionCodeSigningRequirement(hostRequirement(team: ownTeamIdentifier()))
        return ActivityRelay(clients: NSXPCListener(machServiceName: MantleService.clientName), hosts: hosts)
    }

    /// Development builds are signed without a team and match by name only.
    static func hostRequirement(team: String?) -> String {
        let identifier = "identifier \"io.github.vmatheuscouto.Mantle\""
        guard let team else { return identifier }
        return "\(identifier) and anchor apple generic and certificate leaf[subject.OU] = \"\(team)\""
    }

    private static func ownTeamIdentifier() -> String? {
        var code: SecCode?
        var staticCode: SecStaticCode?
        var information: CFDictionary?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code,
              SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode,
              SecCodeCopySigningInformation(staticCode, SecCSFlags(rawValue: kSecCSSigningInformation), &information) == errSecSuccess
        else { return nil }
        return (information as? [CFString: Any])?[kSecCodeInfoTeamIdentifier] as? String
    }
}

import Citadel
import Foundation
import NIOCore
import NIOPosix
import Security

enum DeviceError: LocalizedError {
  case passphraseRequired
  case wrongPassphrase
  case unsupportedKey
  case missingCredentials
  case keyServerUnavailable
  case hostKeyChanged
  case hostNotFound(String)
  case commandFailed(command: String, status: Int, message: String)
  case lunaResponse(String)
  case lunaUnknownMethod(String)
  case lunaServiceNotFound(String)
  case notWebOS
  case invalidResponse
  case timedOut
  case insufficientSpace
  case installFailed(String)
  /// The TV closed the connection before reporting whether an install or uninstall worked.
  case resultNotReported(isUninstall: Bool)
  case repository(String)
  case keychain(OSStatus)

  var errorDescription: String? {
    switch self {
    case .passphraseRequired:
      String(localized: "Enter the key's passphrase.")
    case .wrongPassphrase:
      String(localized: "Incorrect passphrase. Check the one shown in the Developer Mode app on the TV.")
    case .unsupportedKey:
      String(localized: "This private key format isn't supported. Use an RSA or Ed25519 key.")
    case .missingCredentials:
      String(localized: "Sign-in credentials are missing. Edit the TV and enter them again.")
    case .keyServerUnavailable:
      String(localized: "Can't reach the Key Server. Turn it on in the Developer Mode app and try again.")
    case .hostKeyChanged:
      String(localized: "The TV's identity has changed since the last connection. If you reset the TV, use “Forget TV Identity” in its settings.")
    case .hostNotFound(let host):
      String(localized: "Can't find “\(host)” on the network. Check the name, or use the TV's IP address.")
    case .commandFailed(_, let status, let message):
      message.isEmpty ? String(localized: "The command failed on the TV (code \(status)).") : message
    case .lunaResponse(let text), .lunaUnknownMethod(let text), .lunaServiceNotFound(let text):
      text
    case .notWebOS:
      String(localized: "Couldn't find the luna-send command. Is this device really running webOS?")
    case .invalidResponse:
      String(localized: "The TV sent an invalid response.")
    case .timedOut:
      String(localized: "The TV isn't responding. Make sure it's on and on the same network.")
    case .insufficientSpace:
      String(localized: "There isn't enough space on the TV to install this app.")
    case .installFailed(let reason):
      String(localized: "The operation failed: \(reason)")
    case .resultNotReported(let isUninstall):
      isUninstall
        ? String(localized: "The connection closed before the TV reported whether the app was uninstalled.")
        : String(localized: "The connection closed before the TV reported whether the app was installed.")
    case .repository(let message):
      message
    case .keychain(let status):
      String(localized: "Couldn't save the credentials (error \(status)).")
    }
  }

  /// A user-readable message for any error thrown by the networking stack.
  static func message(for error: Error) -> String {
    switch error {
    case is AuthenticationFailed, SSHClientError.allAuthenticationOptionsFailed:
      return String(localized: "The TV rejected the sign-in. Check the user and credentials. With Developer Mode, also make sure the session is active and the key is up to date.")
    case CitadelError.channelCreationFailed, SSHClientError.channelCreationFailed:
      return DeviceError.timedOut.errorDescription ?? ""
    case let error as URLError:
      return message(for: error)
    case let error as SFTPMessage.Status:
      return message(for: error.errorCode)
    case SFTPError.errorStatus(let status):
      return message(for: status.errorCode)
    case SFTPError.connectionClosed, SFTPError.missingResponse:
      return DeviceError.timedOut.errorDescription ?? ""
    case is SFTPError, is DecodingError:
      return DeviceError.invalidResponse.errorDescription ?? ""
    case let error as CocoaError:
      return error.localizedDescription
    case let error as LocalizedError where error.errorDescription != nil:
      return error.errorDescription!
    case is IOError, is ChannelError:
      return String(localized: "Couldn't connect to the TV. Make sure it's on and on the same Wi-Fi network.")
    case let error as NIOConnectionError
      where error.connectionErrors.isEmpty && (error.dnsAError != nil || error.dnsAAAAError != nil):
      return DeviceError.hostNotFound(error.host).errorDescription ?? ""
    case is NIOConnectionError:
      return String(localized: "Can't reach the TV. Check the address and port, and that Developer Mode is on.")
    default:
      // Citadel's handshake errors are internal types with no readable description.
      return String(localized: "The TV closed the connection during sign-in. Make sure Developer Mode is on and try again.")
    }
  }

  /// Repositories and LG's service are the only addresses loaded this way without an error of their
  /// own, so these are about the internet connection rather than the TV.
  private static func message(for error: URLError) -> String {
    switch error.code {
    case .notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff:
      String(localized: "This iPhone isn't connected to the internet.")
    case .cannotFindHost, .dnsLookupFailed, .cannotConnectToHost, .badURL, .unsupportedURL:
      String(localized: "Can't reach the server. Check the address and your internet connection.")
    case .timedOut:
      String(localized: "The server isn't responding. Try again later.")
    case .appTransportSecurityRequiresSecureConnection:
      String(localized: "This address isn't secure. Use one that starts with https.")
    default:
      String(localized: "The connection to the server failed. Check your internet connection and try again.")
    }
  }

  static func message(for status: SFTPStatusCode) -> String {
    switch status {
    case .permissionDenied:
      String(localized: "The TV doesn't allow this file or folder to be changed or read.")
    case .noSuchFile:
      String(localized: "The file or folder doesn't exist on the TV anymore.")
    case .noConnection, .connectionLost:
      DeviceError.timedOut.errorDescription ?? ""
    // The version of SFTP that TVs use has no code for a full disk and reports a general failure.
    // Later versions have 14 for a full disk and 15 for a full quota.
    case .failure, .unknown(14), .unknown(15):
      String(localized: "The TV couldn't read or write the file. Check that it has enough free space.")
    default:
      String(localized: "The TV couldn't complete this operation on the file or folder.")
    }
  }
}

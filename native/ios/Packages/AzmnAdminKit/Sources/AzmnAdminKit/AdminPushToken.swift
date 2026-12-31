import Foundation

/// The device token the admin app hands to `adminSaveMyPushToken`.
public enum AdminPushToken {
    /**
     APNs hands the token over as bytes; the server takes the lowercase hex string, one byte at a time, so a leading zero
     byte keeps both of its characters. This is the only pure part of push registration, which is why it lives here and is
     tested without a device.
     */
    public static func hex(_ data: Data) -> String {
        data.map { String(format: "%02x", $0) }.joined()
    }
}

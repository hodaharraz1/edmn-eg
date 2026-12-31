import Foundation

/// Where the messaging package starts. The chat list, one conversation and the poll loop land with NATIVE-06B; the type
/// exists so the package compiles and the app can link it.
public enum MessagingFeature {
    public static let featureID = "messaging"
}

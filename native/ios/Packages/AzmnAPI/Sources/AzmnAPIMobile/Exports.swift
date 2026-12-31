// A target with no Swift file of its own is treated as empty during package resolution, before the OpenAPIGenerator plugin
// has produced anything, and `xcodebuild` then refuses to resolve the package ("target ... is empty"). This line keeps the
// target non-empty; the generated sources are compiled beside it.
@_exported import OpenAPIRuntime

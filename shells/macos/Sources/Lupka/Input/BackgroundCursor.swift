import AppKit
import Darwin

@MainActor
enum BackgroundCursor {
    // AppKit sets the application cursor, but WindowServer may keep displaying the
    // active application's cursor. Resolve this SPI at runtime for background hover.
    private static let setBackgroundCursor: ((Bool) -> Void)? = {
        typealias ConnectionID = @convention(c) () -> Int32
        typealias SetProperty = @convention(c) (Int32, Int32, CFString, CFTypeRef) -> Int32
        guard let process = dlopen(nil, RTLD_LAZY),
              let connectionSymbol = dlsym(process, "CGSMainConnectionID"),
              let propertySymbol = dlsym(process, "CGSSetConnectionProperty") else { return nil }
        let connectionID = unsafeBitCast(connectionSymbol, to: ConnectionID.self)
        let setProperty = unsafeBitCast(propertySymbol, to: SetProperty.self)
        return { enabled in
            let connection = connectionID()
            let value: CFBoolean = enabled ? kCFBooleanTrue : kCFBooleanFalse
            _ = setProperty(connection, connection, "SetsCursorInBackground" as CFString, value)
        }
    }()

    static func activate() {
        setBackgroundCursor?(true)
    }

    static func deactivate() {
        setBackgroundCursor?(false)
    }
}

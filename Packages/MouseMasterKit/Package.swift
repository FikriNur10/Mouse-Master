// swift-tools-version: 6.0
import PackageDescription

// Mouse Master's application modules live in a single Swift package with one
// library target per Clean Architecture layer.
//
// Why one package with four targets instead of four separate packages: it keeps
// the manifest and the Xcode integration simple while still enforcing the
// dependency rule at compile time. A target can only `import` a module it
// declares as a dependency below — Domain declares none, so it physically
// cannot import the UI, Engine, or Data layers. That is exactly the boundary a
// multi-package split would give us, with far less ceremony.
let package = Package(
    name: "MouseMasterKit",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "MouseMasterDomain", targets: ["MouseMasterDomain"]),
        .library(name: "MouseMasterData", targets: ["MouseMasterData"]),
        .library(name: "MouseMasterEngine", targets: ["MouseMasterEngine"]),
        .library(name: "MouseMasterUI", targets: ["MouseMasterUI"]),
    ],
    targets: [
        // Domain — pure Swift, no framework imports. The innermost layer;
        // everything depends inward on it and it depends on nothing.
        .target(name: "MouseMasterDomain"),

        // Data — persistence and repository implementations. → Domain
        .target(
            name: "MouseMasterData",
            dependencies: ["MouseMasterDomain"]
        ),

        // Engine — CGEventTap, app monitoring, action execution. → Domain
        .target(
            name: "MouseMasterEngine",
            dependencies: ["MouseMasterDomain"]
        ),

        // UI — SwiftUI views and view models. → Domain
        .target(
            name: "MouseMasterUI",
            dependencies: ["MouseMasterDomain"]
        ),

        // Tests for the framework-free domain logic — runnable with `swift test`
        // on any machine, no permissions or running event system required.
        .testTarget(
            name: "MouseMasterDomainTests",
            dependencies: ["MouseMasterDomain"]
        ),

        // Tests for the presentation layer's view models against fake ports —
        // no SwiftUI rendering, no real permission state.
        .testTarget(
            name: "MouseMasterUITests",
            dependencies: ["MouseMasterUI", "MouseMasterDomain"]
        ),

        // Tests for the CoreGraphics -> domain translation, against constructed
        // CGEvents. The tap itself needs live input and is verified by running.
        .testTarget(
            name: "MouseMasterEngineTests",
            dependencies: ["MouseMasterEngine", "MouseMasterDomain"]
        ),

        // Tests for the JSON file repository, using throwaway temp directories.
        .testTarget(
            name: "MouseMasterDataTests",
            dependencies: ["MouseMasterData", "MouseMasterDomain"]
        ),
    ]
)

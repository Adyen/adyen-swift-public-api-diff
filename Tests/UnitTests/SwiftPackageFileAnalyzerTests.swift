//
// Copyright (c) 2024 Adyen N.V.
//
// This file is open source and available under the MIT license. See the LICENSE file for more info.
//

@testable import PADCore
@testable import PADPackageFileAnalyzer
@testable import PADProjectBuilder
import ShellModule

@testable import SwiftPackageFileHelperModule

import Testing
import Foundation

@Suite
struct SwiftPackageFileAnalyzerTests {

    @Test func noPackageLibraryDifferencesCauseNoChanges() throws {

        var fileHandler = MockFileHandler()
        fileHandler.handleFileExists = { _ in
            return true
        }
        var shell = MockShell()
        shell.handleExecute = { _ in
            let packageDescription = SwiftPackageDescription(
                defaultLocalization: "en-en",
                name: "Name",
                toolsVersion: "1.0"
            )
            let encodedPackageDescription = try! JSONEncoder().encode(packageDescription)
            return String(data: encodedPackageDescription, encoding: .utf8)!
        }

        let projectAnalyzer = SwiftPackageFileAnalyzer(
            fileHandler: fileHandler,
            shell: shell,
            logger: nil
        )

        let changes = try projectAnalyzer.analyze(
            oldProjectUrl: URL(filePath: "NewPackage"),
            newProjectUrl: URL(filePath: "NewPackage")
        )

        let expectedChanges: [Change] = []
        #expect(changes.changes == expectedChanges)
    }

    @Test func packageLibraryDifferencesCauseChanges() throws {

        var fileHandler = MockFileHandler()
        fileHandler.handleFileExists = { _ in
            return true
        }

        var shell = MockShell()
        shell.handleExecute = { command in
            let packageDescription: SwiftPackageDescription

            if command.range(of: "NewPackage") != nil {
                packageDescription = SwiftPackageDescription(
                    defaultLocalization: "en-us",
                    name: "New Name",
                    platforms: [
                        .init(name: "iOS", version: "15.0"),
                        .init(name: "macOS", version: "10.0"),
                        .init(name: "visionOS", version: "1.0")
                    ],
                    products: [
                        .init(name: "New Library", targets: ["New Target"]),
                        .init(name: "Some Library", targets: ["Some Target", "New Target"])
                    ],
                    targets: [
                        .init(name: "New Target", type: .binary, path: "new/path", moduleType: .swiftTarget),
                        .init(
                            name: "Some Target",
                            type: .library,
                            path: "some/new/path",
                            moduleType: .swiftTarget,
                            productDependencies: ["Some Product Dependency", "New Product Dependency"],
                            targetDependencies: ["Some Target Dependency", "New Target Dependency"],
                            resources: [
                                .init(path: "copy-path", rule: .copy),
                                .init(path: "process-path", rule: .process([:])),
                                .init(path: "process-localization-path", rule: .process(["localization":"en_US"])),
                            ]
                        )
                    ],
                    toolsVersion: "1.0"
                )
            } else {
                packageDescription = SwiftPackageDescription(
                    defaultLocalization: "nl-nl",
                    name: "Old Name",
                    platforms: [
                        .init(name: "iOS", version: "12.0"),
                        .init(name: "macOS", version: "10.0"),
                        .init(name: "driverKit", version: "1.0")
                    ],
                    products: [
                        .init(name: "Old Library", targets: ["Old Target"]),
                        .init(name: "Some Library", targets: ["Some Target", "Old Target"])
                    ],
                    targets: [
                        .init(name: "Old Target", type: .test, path: "old/path", moduleType: .swiftTarget),
                        .init(
                            name: "Some Target",
                            type: .binary,
                            path: "some/old/path",
                            moduleType: .swiftTarget,
                            productDependencies: ["Some Product Dependency", "Old Product Dependency"],
                            targetDependencies: ["Some Target Dependency", "Old Target Dependency"],
                            resources: [
                                .init(path: "new-copy-path", rule: .copy),
                                .init(path: "process-path", rule: .process(["localization":"en_US"])),
                                .init(path: "process-localization-path", rule: .process([:])),
                                .init(path: "embedd-in-code-path", rule: .embeddInCode),
                            ]
                        )
                    ],
                    toolsVersion: "2.0"
                )
            }

            let encodedPackageDescription = try! JSONEncoder().encode(packageDescription)
            return String(data: encodedPackageDescription, encoding: .utf8)!
        }

        let projectAnalyzer = SwiftPackageFileAnalyzer(
            fileHandler: fileHandler,
            shell: shell,
            logger: nil
        )

        let changes = try projectAnalyzer.analyze(
            oldProjectUrl: URL(filePath: "OldPackage"),
            newProjectUrl: URL(filePath: "NewPackage")
        )

        let expectedChanges: [Change] = [
            .init(
                changeType: .modification(
                    oldDescription: "// swift-tools-version: 2.0",
                    newDescription: "// swift-tools-version: 1.0"
                ),
                parentPath: "Package.swift",
                listOfChanges: []
            ),
            .init(
                changeType: .modification(
                    oldDescription: "defaultLocalization: \"nl-nl\"",
                    newDescription: "defaultLocalization: \"en-us\""
                ),
                parentPath: "Package.swift",
                listOfChanges: []
            ),
            .init(
                changeType: .modification(
                    oldDescription: "name: \"Old Name\"",
                    newDescription: "name: \"New Name\""
                ),
                parentPath: "Package.swift",
                listOfChanges: []
            ),
            .init(
                changeType: .modification(
                    oldDescription: "platforms: [.iOS(12.0), .macOS(10.0), .driverKit(1.0)]",
                    newDescription: "platforms: [.iOS(15.0), .macOS(10.0), .visionOS(1.0)]"
                ),
                parentPath: "Package.swift",
                listOfChanges: [
                    "Added .visionOS(1.0)",
                    "Changed from .iOS(12.0) to .iOS(15.0)",
                    "Removed .driverKit(1.0)"
                ]
            ),
            .init(
                changeType: .addition(
                    description: ".library(name: \"New Library\", targets: [\"New Target\"])"
                ),
                parentPath: ".products",
                listOfChanges: []
            ),
            .init(
                changeType: .modification(
                    oldDescription: ".library(name: \"Some Library\", targets: [\"Some Target\", \"Old Target\"])",
                    newDescription: ".library(name: \"Some Library\", targets: [\"Some Target\", \"New Target\"])"
                ),
                parentPath: ".products",
                listOfChanges: [
                    "Added target \"New Target\"",
                    "Removed target \"Old Target\""
                ]
            ),
            .init(
                changeType: .removal(
                    description: ".library(name: \"Old Library\", targets: [\"Old Target\"])"
                ),
                parentPath: ".products",
                listOfChanges: []
            ),
            .init(
                changeType: .addition(
                    description: ".binaryTarget(name: \"New Target\", path: \"new/path\")"
                ),
                parentPath: ".targets",
                listOfChanges: []
            ),
            .init(
                changeType: .modification(
                    oldDescription: ".binaryTarget(name: \"Some Target\", dependencies: [.target(name: \"Some Target Dependency\"), .target(name: \"Old Target Dependency\"), .product(name: \"Some Product Dependency\", ...), .product(name: \"Old Product Dependency\", ...)], path: \"some/old/path\")",
                    newDescription: ".target(name: \"Some Target\", dependencies: [.target(name: \"Some Target Dependency\"), .target(name: \"New Target Dependency\"), .product(name: \"Some Product Dependency\", ...), .product(name: \"New Product Dependency\", ...)], path: \"some/new/path\")"
                ),
                parentPath: ".targets",
                listOfChanges: [
                    "Added resource .copy(\"copy-path\")",
                    "Changed resource from `.process(\"process-path\", localization: \"en_US\")` to `.process(\"process-path\")`",
                    "Changed resource from `.process(\"process-localization-path\")` to `.process(\"process-localization-path\", localization: \"en_US\")`",
                    "Removed resource .copy(\"new-copy-path\")",
                    "Removed resource .embeddInCode(\"embedd-in-code-path\")",
                    "Added dependency .target(name: \"New Target Dependency\")",
                    "Added dependency .product(name: \"New Product Dependency\", ...)",
                    "Changed path from \"some/old/path\" to \"some/new/path\"",
                    "Changed type from `.binaryTarget` to `.target`",
                    "Removed dependency .target(name: \"Old Target Dependency\")",
                    "Removed dependency .product(name: \"Old Product Dependency\", ...)"
                ].sorted()
            ),
            .init(
                changeType: .removal(
                    description: ".testTarget(name: \"Old Target\", path: \"old/path\")"
                ),
                parentPath: ".targets",
                listOfChanges: []
            )
        ]
        
        #expect(changes.changes == expectedChanges)
    }

    @Test func resourcePathsAreRelativeToTheProjectDirectory() throws {

        var fileHandler = MockFileHandler()
        fileHandler.handleFileExists = { _ in true }

        var shell = MockShell()
        shell.handleExecute = { command in
            let isNew = command.range(of: "NewPackage") != nil
            let basePath = isNew ? "/tmp/NewPackage" : "/tmp/OldPackage"

            let packageDescription = SwiftPackageDescription(
                defaultLocalization: "en-us",
                name: "Name",
                targets: [
                    .init(
                        name: "Target",
                        type: .library,
                        path: "Sources/Target",
                        moduleType: .swiftTarget,
                        resources: [
                            .init(path: "\(basePath)/Resources/unchanged", rule: .copy),
                            .init(path: "\(basePath)/Resources/\(isNew ? "added" : "removed")", rule: .copy)
                        ]
                    )
                ],
                toolsVersion: "1.0"
            )
            guard let data = try? JSONEncoder().encode(packageDescription),
                  let json = String(data: data, encoding: .utf8)
            else {
                Issue.record("Failed to encode the package description")
                return ""
            }
            return json
        }

        let projectAnalyzer = SwiftPackageFileAnalyzer(fileHandler: fileHandler, shell: shell, logger: nil)

        let changes = try projectAnalyzer.analyze(
            oldProjectUrl: URL(filePath: "/tmp/OldPackage"),
            newProjectUrl: URL(filePath: "/tmp/NewPackage")
        )

        let listOfChanges = changes.changes.flatMap(\.listOfChanges)
        #expect(listOfChanges.contains("Added resource .copy(\"Resources/added\")"))
        #expect(listOfChanges.contains("Removed resource .copy(\"Resources/removed\")"))
        #expect(!listOfChanges.contains { $0.contains("unchanged") })
    }

    @Test func projectCausesNoChanges() throws {

        var fileHandler = MockFileHandler()
        fileHandler.handleFileExists = { _ in
            return false // Package.swift file does not exist
        }
        let projectAnalyzer = SwiftPackageFileAnalyzer(
            fileHandler: fileHandler,
            shell: Shell(logger: nil),
            logger: nil
        )

        let changes = try projectAnalyzer.analyze(
            oldProjectUrl: URL(filePath: "OldProject"),
            newProjectUrl: URL(filePath: "NewProject")
        )

        let expectedChanges: [Change] = []
        #expect(changes.changes == expectedChanges)
    }
}

import Testing
import Foundation
import MouseMasterDomain
@testable import MouseMasterUI

@MainActor
@Suite("MappingsViewModel")
struct MappingsViewModelTests {
    // Reuses the coordinator suite's fakes rather than duplicating them; the
    // coordinator is only here to observe `isRecording`.
    private typealias Fakes = RemappingCoordinatorTests

    private struct Harness {
        let vm: MappingsViewModel
        let store: ConfigurationStore
        let repo: ConfigurationStoreTests.MockRepository
        let coordinator: RemappingCoordinator
        let source: ControllableEventSource
    }

    private func makeHarness(_ config: Configuration = .makeDefault()) -> Harness {
        let repo = ConfigurationStoreTests.MockRepository(config)
        let store = ConfigurationStore(repository: repo)
        let coordinator = RemappingCoordinator(
            engine: Fakes.MockEngine(),
            permissions: PermissionsViewModel(service: Fakes.MockPermissionService(ready: true)),
            configuration: store,
            frontmostApp: Fakes.MockFrontmostAppProvider(nil)
        )
        let source = ControllableEventSource()
        let vm = MappingsViewModel(store: store, source: source, coordinator: coordinator)
        return Harness(vm: vm, store: store, repo: repo, coordinator: coordinator, source: source)
    }

    private let mapping = Mapping(trigger: .button(.extra(4), click: .single, modifiers: []), action: .doNothing)

    @Test("save(isNew: true) adds and persists the mapping")
    func saveNew() {
        let h = makeHarness()
        h.vm.save(mapping, isNew: true)
        #expect(h.vm.mappings == [mapping])
        #expect(h.repo.saved.count == 1)
    }

    @Test("save(isNew: false) updates in place without duplicating")
    func saveExisting() {
        let h = makeHarness()
        h.vm.save(mapping, isNew: true)
        var edited = mapping
        edited.action = .system(.playPause)

        h.vm.save(edited, isNew: false)
        #expect(h.vm.mappings == [edited])
    }

    // An "edit" of a mapping deleted elsewhere (e.g. via import) must not
    // resurrect it.
    @Test("save(isNew: false) of an unknown mapping does not add it")
    func saveExistingUnknown() {
        let h = makeHarness()
        h.vm.save(mapping, isNew: false)
        #expect(h.vm.mappings.isEmpty)
    }

    @Test("toggle and delete go through the store")
    func toggleAndDelete() {
        let h = makeHarness()
        h.vm.save(mapping, isNew: true)

        h.vm.toggle(mapping.id)
        #expect(h.vm.mappings.first?.isEnabled == false)
        h.vm.delete(mapping.id)
        #expect(h.vm.mappings.isEmpty)
        #expect(h.repo.saved.count == 3)
    }

    // Only the global profile's mappings are listed; app profiles are separate.
    @Test("mappings lists only the global profile")
    func listsGlobalOnly() {
        let appMapping = Mapping(trigger: .scroll(.up, modifiers: []), action: .doNothing)
        let h = makeHarness(Configuration(profiles: [
            Profile(name: "Safari", scope: .app(bundleIdentifier: "com.apple.Safari"), mappings: [appMapping]),
            Profile(name: "Global", scope: .global, mappings: [mapping]),
        ]))
        #expect(h.vm.mappings == [mapping])
    }

    @Test("makeEditor creates a new or editing editor")
    func makeEditorModes() {
        let h = makeHarness()
        #expect(!h.vm.makeEditor().isEditing)
        let editing = h.vm.makeEditor(for: mapping)
        #expect(editing.isEditing)
        #expect(editing.buildMapping()?.id == mapping.id)
    }

    // The editor's recording must reach the coordinator, otherwise pressing an
    // already-mapped button while recording would fire its action.
    @Test("editor recording toggles the coordinator's isRecording")
    func editorDrivesCoordinatorRecording() async {
        let h = makeHarness()
        let editor = h.vm.makeEditor()

        editor.startRecording()
        #expect(h.coordinator.isRecording)
        #expect(await waitUntil { h.source.subscriptions == 1 })
        h.source.send(MouseEvent(kind: .buttonDown(.middle)))
        #expect(await waitUntil { !editor.isRecording })
        #expect(!h.coordinator.isRecording)
    }
}

// MARK: - Profile selection

extension MappingsViewModelTests {
    private func harnessWithApps() -> Harness {
        makeHarness(Configuration(profiles: [
            Profile(name: "safari", scope: .app(bundleIdentifier: "com.apple.Safari")),
            Profile(name: "Default", scope: .global),
            Profile(name: "Music", scope: .app(bundleIdentifier: "com.apple.Music")),
        ]))
    }

    // Global first regardless of storage order, then apps case-insensitively.
    @Test("profiles list Global first, then apps by title")
    func profileOrder() {
        let h = harnessWithApps()
        #expect(h.vm.profiles.map(\.title) == ["Global", "Music", "safari"])
        #expect(h.vm.profiles.first?.isGlobal == true)
        #expect(h.vm.profiles.last?.bundleIdentifier == "com.apple.Safari")
    }

    @Test("selection defaults to Global")
    func defaultSelection() {
        let h = harnessWithApps()
        #expect(h.vm.selectedProfile?.isGlobal == true)
    }

    @Test("edits go to the selected app profile, not Global")
    func editsTargetSelectedProfile() throws {
        let h = harnessWithApps()
        let music = try #require(h.vm.profiles.first { $0.title == "Music" })
        h.vm.selectedProfileID = music.id

        h.vm.save(mapping, isNew: true)
        #expect(h.vm.mappings == [mapping])
        #expect(h.store.globalMappings.isEmpty)

        var edited = mapping
        edited.action = .system(.nextTrack)
        h.vm.save(edited, isNew: false)
        h.vm.toggle(mapping.id)
        #expect(h.store.mappings(inProfile: music.id).first?.action == .system(.nextTrack))
        #expect(h.store.mappings(inProfile: music.id).first?.isEnabled == false)

        h.vm.delete(mapping.id)
        #expect(h.vm.mappings.isEmpty)
    }

    @Test("adding an app profile selects it")
    func addSelects() {
        let h = makeHarness()
        h.vm.addAppProfile(bundleIdentifier: "com.apple.Notes", name: "Notes")
        #expect(h.vm.selectedProfile?.title == "Notes")
        #expect(h.vm.selectedProfile?.bundleIdentifier == "com.apple.Notes")
        #expect(h.vm.profiles.count == 2)
    }

    @Test("removing the selected app profile returns to Global")
    func deleteSelected() throws {
        let h = harnessWithApps()
        let safari = try #require(h.vm.profiles.first { $0.title == "safari" })
        h.vm.selectedProfileID = safari.id

        h.vm.deleteSelectedProfile()
        #expect(h.vm.selectedProfile?.isGlobal == true)
        #expect(!h.vm.profiles.contains { $0.id == safari.id })
    }

    @Test("remove is a no-op while Global is selected")
    func deleteGlobalNoOp() {
        let h = harnessWithApps()
        h.vm.deleteSelectedProfile()
        #expect(h.vm.profiles.count == 3)
    }

    // A stale selection (profile removed underneath, e.g. by Import → Replace)
    // falls back to Global rather than editing nothing.
    @Test("a stale selection falls back to Global")
    func staleSelection() {
        let h = harnessWithApps()
        h.vm.selectedProfileID = UUID()
        #expect(h.vm.selectedProfile?.isGlobal == true)
        h.vm.save(mapping, isNew: true)
        #expect(h.store.globalMappings == [mapping])
    }

    // With no global profile, the first global edit creates one.
    @Test("with only app profiles, Global edits create the global profile")
    func noGlobalProfile() {
        let h = makeHarness(Configuration(profiles: [
            Profile(name: "Safari", scope: .app(bundleIdentifier: "com.apple.Safari")),
        ]))
        #expect(h.vm.selectedProfile == nil)
        h.vm.save(mapping, isNew: true)
        #expect(h.vm.selectedProfile?.isGlobal == true)
        #expect(h.vm.mappings == [mapping])
    }
}

// MARK: - Profile enable switch

extension MappingsViewModelTests {
    @Test("options report each profile's enabled state")
    func optionsCarryEnabled() {
        let h = makeHarness(Configuration(profiles: [
            Profile(name: "Default", scope: .global),
            Profile(name: "Safari", scope: .app(bundleIdentifier: "com.apple.Safari"), isEnabled: false),
        ]))
        #expect(h.vm.profiles.map(\.isEnabled) == [true, false])
    }

    @Test("the switch acts on the selected profile only")
    func switchTargetsSelection() throws {
        let h = makeHarness()
        h.vm.addAppProfile(bundleIdentifier: "com.apple.Notes", name: "Notes")
        h.vm.setSelectedProfileEnabled(false)
        #expect(h.vm.selectedProfile?.isEnabled == false)
        let global = try #require(h.vm.profiles.first { $0.isGlobal })
        #expect(global.isEnabled)
    }

    // Global can be switched off too; resolution already supports it.
    @Test("Global can be switched off")
    func globalOff() {
        let h = makeHarness()
        h.vm.setSelectedProfileEnabled(false)
        #expect(h.vm.selectedProfile?.isGlobal == true)
        #expect(h.vm.selectedProfile?.isEnabled == false)
    }

    @Test("the switch is a no-op when there is no profile")
    func switchWithoutProfile() {
        let h = makeHarness(Configuration(profiles: []))
        h.vm.setSelectedProfileEnabled(false)
        #expect(h.vm.profiles.isEmpty)
        #expect(h.repo.saved.isEmpty)
    }
}

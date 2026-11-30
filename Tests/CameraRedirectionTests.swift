import XCTest

/// Sharing this Mac's cameras — the USB one included — with the Windows session.
///
/// Only Windows App can do it. The bundled FreeRDP says as much itself: "this build does
/// not support [MS-RDPECAM] camera redirection channel", and it has no option to pass, so
/// the test for the FreeRDP side is that nothing is invented to make it look supported.
@MainActor
final class CameraRedirectionTests: StoreTestCase {
    private func machine(_ configure: (inout Machine) -> Void = { _ in }) -> Machine {
        var m = makeMachine("reception")
        m.hostname = "reception.local"
        configure(&m)
        return m
    }

    // MARK: What Windows App is handed

    func testSharingTheCameraRedirectsEveryCamera() {
        let text = Launcher.rdpFileContents(for: machine { $0.sharesCamera = true })
        XCTAssertTrue(text.contains("camerastoredirect:s:*"), text)
    }

    /// The property has no "off" value; its default is to redirect nothing, so off means
    /// writing no line at all rather than a line that says none.
    func testNotSharingItWritesNoCameraLine() {
        let text = Launcher.rdpFileContents(for: machine())
        XCTAssertFalse(text.lowercased().contains("camerastoredirect"), text)
    }

    func testTheCameraIsOffForAMachineNobodyConfigured() {
        XCTAssertFalse(Machine().sharesCamera)
    }

    /// A list written by an older copy of the app on another Mac has no such key.
    func testAFileWithoutTheKeyDecodes() throws {
        let json = """
        {"version":1,"machines":[{"id":"\(UUID().uuidString)","name":"reception"}]}
        """
        let document = try Self.decoder().decode(StoreDocument.self, from: Data(json.utf8))
        XCTAssertEqual(document.machines.count, 1)
        XCTAssertFalse(document.machines[0].sharesCamera)
    }

    // MARK: Which client carries it

    /// The decision this makes: FreeRDP would connect and simply have no camera, which
    /// reads as the setting doing nothing. Windows App asks for the password instead,
    /// which is at least visible — and the edit form says so.
    func testACameraMachineGoesToWindowsAppEvenWithASavedPassword() {
        XCTAssertEqual(
            Launcher.autoRoute(hasWindowsApp: true, hasFreeRDP: true,
                               hasSavedPassword: true, wantsCamera: true),
            .windowsApp)
    }

    /// Without Windows App there is nothing that can carry it, and a connection is worth
    /// more than a camera, so the password still wins.
    func testWithoutWindowsAppItStillGoesToFreeRDP() {
        XCTAssertEqual(
            Launcher.autoRoute(hasWindowsApp: false, hasFreeRDP: true,
                               hasSavedPassword: true, wantsCamera: true),
            .freerdp)
    }

    func testAMachineWithoutACameraRoutesAsBefore() {
        XCTAssertEqual(
            Launcher.autoRoute(hasWindowsApp: true, hasFreeRDP: true,
                               hasSavedPassword: true, wantsCamera: false),
            .freerdp)
        XCTAssertEqual(
            Launcher.autoRoute(hasWindowsApp: true, hasFreeRDP: true,
                               hasSavedPassword: false, wantsCamera: false),
            .windowsApp)
    }

    // MARK: Nothing pretended on the FreeRDP side

    /// FreeRDP is given no camera argument at all. Passing `/camera` to a build without
    /// the channel is an unknown option, and inventing one would turn a setting that does
    /// nothing into a connection that does not start.
    func testFreeRDPIsGivenNoCameraArgument() {
        let invocation = Launcher.freeRDPInvocation(for: machine { $0.sharesCamera = true })
        for argument in invocation.arguments {
            XCTAssertFalse(argument.lowercased().contains("camera"), argument)
        }
    }

    /// The setting travels in the shared list like the other session options, so the
    /// machine behaves the same from whichever Mac connects to it.
    func testItIsSharedWithTheOtherMacs() throws {
        let store = makeStore()
        store.add(machine { $0.sharesCamera = true })
        XCTAssertEqual(try readFromDisk().first?.sharesCamera, true)
    }
}

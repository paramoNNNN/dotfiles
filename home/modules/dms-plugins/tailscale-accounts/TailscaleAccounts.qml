import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.Services
import qs.Widgets
import qs.Modules.Plugins

PluginComponent {
    id: root

    property var profiles: []
    property string profileError: ""
    property bool bothAvailable: false
    property bool secondaryRunning: false
    property string loginUrl: ""
    readonly property string secondaryUnit: "carbauto-tailnet.service"
    readonly property string bothLabel: "Both (Paranas + Carbauto)"
    readonly property string resumePrefs: JSON.stringify({ WantRunning: true, WantRunningSet: true })

    readonly property var selectedProfile: profiles.find(profile => profile.selected) || null
    readonly property var paranasProfile: profiles.find(profile => profile.tailnet === "hs.paranas.ir") || null
    readonly property string selectedLabel: {
        if (secondaryRunning)
            return bothLabel;
        if (!selectedProfile)
            return TailscaleService.connected ? TailscaleService.tailnetName : "Disconnected";
        return selectedProfile.nickname || selectedProfile.account || selectedProfile.tailnet;
    }

    Ref {
        service: TailscaleService
    }

    ccWidgetIcon: "device_hub"
    ccWidgetPrimaryText: "Tailscale"
    ccWidgetSecondaryText: profileError.length > 0 ? "Account access unavailable" : selectedLabel
    ccWidgetIsActive: TailscaleService.connected || secondaryRunning

    onCcWidgetToggled: {
        if (!TailscaleService.available || switchProcess.running)
            return;
        if (secondaryRunning)
            runConnectionCommand(["sh", "-c", 'systemctl stop "$1" && tailscale down', "disconnect", secondaryUnit]);
        else if (TailscaleService.connected)
            TailscaleService.disconnectTailscale(null);
        else if (selectedProfile)
            runConnectionCommand(["tailscale", "debug", "localapi", "PATCH", "/localapi/v0/prefs", resumePrefs]);
        else
            TailscaleService.connectTailscale(null);
    }

    function refreshProfiles() {
        if (!profilesProcess.running)
            profilesProcess.running = true;
        if (!secondaryProcess.running)
            secondaryProcess.running = true;
    }

    function parseProfiles(output) {
        try {
            const parsed = JSON.parse(output);
            profiles = Array.isArray(parsed) ? parsed : [];
            profileError = "";
        } catch (error) {
            profiles = [];
            profileError = "Could not read Tailscale accounts";
        }
    }

    function runConnectionCommand(command) {
        if (switchProcess.running)
            return;
        switchProcess.command = command;
        switchProcess.running = true;
    }

    function connectBoth() {
        if (!paranasProfile)
            return;
        // Resume the saved profile without applying the CLI's default control server.
        runConnectionCommand(["sh", "-c",
            'tailscale switch "$1" && tailscale debug localapi PATCH /localapi/v0/prefs "$2" && systemctl start "$3"',
            "connect-both", paranasProfile.id, resumePrefs, secondaryUnit]);
    }

    Process {
        id: secondaryProcess
        command: ["systemctl", "show", "-p", "LoadState", "-p", "ActiveState", root.secondaryUnit]
        stdout: StdioCollector {
            onStreamFinished: {
                root.bothAvailable = text.includes("LoadState=loaded");
                root.secondaryRunning = /^ActiveState=(active|activating)$/m.test(text);
                if (root.secondaryRunning)
                    loginProcess.running = true;
                else
                    root.loginUrl = "";
            }
        }
    }

    Process {
        id: loginProcess
        command: ["cat", "/run/carbauto-tailnet/login-url"]
        stdout: StdioCollector {
            onStreamFinished: root.loginUrl = text.trim()
        }
    }

    Process {
        id: profilesProcess
        command: ["tailscale", "switch", "--list", "--json"]

        stdout: StdioCollector {
            onStreamFinished: root.parseProfiles(text)
        }

        stderr: StdioCollector {
            onStreamFinished: {
                const message = text.trim();
                if (message.length > 0)
                    root.profileError = message;
            }
        }
    }

    Process {
        id: switchProcess

        stdout: StdioCollector {}
        stderr: StdioCollector {
            id: connectionErrors
        }

        onExited: exitCode => {
            if (exitCode === 0)
                root.loginUrl = "";
            else
                ToastService.showError("Tailscale connection change failed", connectionErrors.text.trim());
            refreshProfiles();
            TailscaleService.refresh(null);
        }
    }

    Timer {
        interval: 10000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: root.refreshProfiles()
    }

    ccDetailContent: Component {
        Rectangle {
            implicitHeight: details.implicitHeight + Theme.spacingM * 2
            radius: Theme.cornerRadius
            color: Theme.nestedSurface
            border.color: Theme.outlineMedium
            border.width: Theme.layerOutlineWidth

            Column {
                id: details
                anchors.fill: parent
                anchors.margins: Theme.spacingM
                spacing: Theme.spacingS

                StyledText {
                    text: root.secondaryRunning ? root.bothLabel : TailscaleService.connected ? "Connected" : "Disconnected"
                    color: Theme.surfaceText
                    font.pixelSize: Theme.fontSizeLarge
                    font.weight: Font.Medium
                }

                StyledText {
                    visible: TailscaleService.tailnetName.length > 0
                    text: TailscaleService.tailnetName
                    color: Theme.surfaceVariantText
                    font.pixelSize: Theme.fontSizeSmall
                    width: parent.width
                    elide: Text.ElideRight
                }

                DankDropdown {
                    width: parent.width
                    text: "Account"
                    enabled: root.profiles.length > 0 && !switchProcess.running
                    currentValue: root.selectedLabel
                    options: {
                        const accounts = root.profiles.map(profile => profile.nickname || profile.account || profile.tailnet);
                        return root.bothAvailable && root.paranasProfile ? accounts.concat([root.bothLabel]) : accounts;
                    }
                    onValueChanged: value => {
                        if (value === root.bothLabel) {
                            root.connectBoth();
                            return;
                        }
                        const profile = root.profiles.find(item => (item.nickname || item.account || item.tailnet) === value);
                        if (!profile)
                            return;
                        if (root.secondaryRunning)
                            root.runConnectionCommand(["sh", "-c",
                                'systemctl stop "$1" && tailscale switch "$2"',
                                "switch-account", root.secondaryUnit, profile.id]);
                        else if (!profile.selected)
                            root.runConnectionCommand(["tailscale", "switch", profile.id]);
                    }
                }

                DankButton {
                    visible: root.secondaryRunning && root.loginUrl.startsWith("https://vpn.k8s.carbauto.ir/")
                    text: "Sign in to Carbauto"
                    onClicked: Qt.openUrlExternally(root.loginUrl)
                }

                StyledText {
                    visible: root.profileError.length > 0
                    text: root.profileError
                    color: Theme.error
                    font.pixelSize: Theme.fontSizeSmall
                    width: parent.width
                    wrapMode: Text.Wrap
                }

                StyledText {
                    visible: root.profiles.length < 2 && root.profileError.length === 0
                    text: "Add another account with ‘tailscale login’, then select it here."
                    color: Theme.surfaceVariantText
                    font.pixelSize: Theme.fontSizeSmall
                    width: parent.width
                    wrapMode: Text.Wrap
                }
            }
        }
    }
}

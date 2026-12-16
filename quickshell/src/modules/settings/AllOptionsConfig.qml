import "../../components"
import "../../core"
import "../../core/functions"
import QtQuick
import QtQuick.Layouts

ContentPage {
    id: root

    property var allSettings: []
    property bool initialized: false
    property string statusMessage: ""
    readonly property var filteredSettings: {
        const query = searchField.text.trim().toLowerCase();
        if (!query)
            return root.allSettings;

        return root.allSettings.filter((entry) => {
            return entry.path.toLowerCase().includes(query) || String(entry.value).toLowerCase().includes(query);
        });
    }

    function appendLeaves(value, path, output) {
        if (value !== null && typeof value === "object" && !Array.isArray(value)) {
            const keys = Object.keys(value).sort();
            for (const key of keys) {
                appendLeaves(value[key], path ? `${path}.${key}` : key, output);
            }
            return ;
        }
        let kind = "null";
        if (Array.isArray(value))
            kind = "array";
        else if (typeof value === "boolean")
            kind = "boolean";
        else if (typeof value === "number")
            kind = Number.isInteger(value) ? "integer" : "number";
        else if (typeof value === "string")
            kind = "string";
        output.push({
            "path": path,
            "value": value,
            "kind": kind
        });
    }

    function refreshSettings() {
        const plainConfig = ObjectUtils.toPlainObject(Config.options);
        const entries = [];
        appendLeaves(plainConfig, "", entries);
        allSettings = entries;
    }

    function writeValue(path, value) {
        const keys = path.split(".");
        let target = Config.options;
        for (let i = 0; i < keys.length - 1; ++i) {
            if (!target[keys[i]] || typeof target[keys[i]] !== "object")
                target[keys[i]] = {
            };

            target = target[keys[i]];
        }
        target[keys[keys.length - 1]] = value;
        statusMessage = Translation.tr("Saved") + `: ${path}`;
    }

    forceWidth: true
    Component.onCompleted: {
        refreshSettings();
        initialized = true;
    }

    MaterialTextField {
        id: searchField

        Layout.fillWidth: true
        placeholderText: Translation.tr("Search settings by name or value")
        onTextChanged: root.statusMessage = ""
    }

    ContentSection {
        icon: "manage_search"
        title: Translation.tr("All configuration options")

        StyledText {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            text: Translation.tr("Every option currently loaded from config.json is shown below. Booleans and simple values save when changed; edit arrays or structured values as JSON and press Apply.")
            color: Appearance.colors.colOnLayer1
        }

        RowLayout {
            Layout.fillWidth: true

            StyledText {
                Layout.fillWidth: true
                text: Translation.tr("%1 settings").arg(root.filteredSettings.length)
                color: Appearance.colors.colOnLayer2
            }

            StyledText {
                visible: root.statusMessage.length > 0
                text: root.statusMessage
                color: Appearance.colors.colPrimary
            }

            RippleButtonWithIcon {
                materialIcon: "refresh"
                mainText: Translation.tr("Refresh")
                onClicked: root.refreshSettings()
            }

        }

        Repeater {
            model: root.filteredSettings

            delegate: Rectangle {
                id: settingCard

                required property var modelData

                Layout.fillWidth: true
                implicitHeight: editorColumn.implicitHeight + 20
                radius: Appearance.rounding.small
                color: Appearance.colors.colLayer2

                ColumnLayout {
                    id: editorColumn

                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 6

                    RowLayout {
                        Layout.fillWidth: true

                        StyledText {
                            Layout.fillWidth: true
                            text: settingCard.modelData.path
                            color: Appearance.colors.colOnLayer2
                            wrapMode: Text.WrapAnywhere
                        }

                        StyledText {
                            text: settingCard.modelData.kind
                            color: Appearance.colors.colOnLayer2
                            font.pixelSize: Appearance.font.pixelSize.smaller
                        }

                    }

                    ConfigSwitch {
                        visible: settingCard.modelData.kind === "boolean"
                        text: settingCard.modelData.value ? Translation.tr("Enabled") : Translation.tr("Disabled")
                        checked: Boolean(settingCard.modelData.value)
                        onCheckedChanged: {
                            if (root.initialized)
                                root.writeValue(settingCard.modelData.path, checked);

                        }
                    }

                    MaterialTextField {
                        visible: (settingCard.modelData.kind === "string" && String(settingCard.modelData.value).length <= 120 && !String(settingCard.modelData.value).includes("\n")) || settingCard.modelData.kind === "integer" || settingCard.modelData.kind === "number"
                        Layout.fillWidth: true
                        text: settingCard.modelData.value === null ? "" : String(settingCard.modelData.value)
                        placeholderText: settingCard.modelData.kind === "string" ? Translation.tr("Value") : Translation.tr("Number")
                        echoMode: /(^|\.)(key|token|password|secret)(\.|$)/i.test(settingCard.modelData.path) ? TextInput.Password : TextInput.Normal
                        onEditingFinished: {
                            if (settingCard.modelData.kind === "string") {
                                root.writeValue(settingCard.modelData.path, text);
                            } else {
                                const value = Number(text);
                                if (Number.isFinite(value))
                                    root.writeValue(settingCard.modelData.path, settingCard.modelData.kind === "integer" ? Math.trunc(value) : value);
                                else
                                    root.statusMessage = Translation.tr("Enter a valid number") + `: ${settingCard.modelData.path}`;
                            }
                        }
                    }

                    RowLayout {
                        visible: settingCard.modelData.kind === "array" || settingCard.modelData.kind === "null" || (settingCard.modelData.kind === "string" && (String(settingCard.modelData.value).length > 120 || String(settingCard.modelData.value).includes("\n")))
                        Layout.fillWidth: true

                        MaterialTextArea {
                            id: structuredValue

                            Layout.fillWidth: true
                            Layout.preferredHeight: 96
                            text: settingCard.modelData.kind === "string" ? String(settingCard.modelData.value) : JSON.stringify(settingCard.modelData.value, null, 2)
                            placeholderText: settingCard.modelData.kind === "string" ? Translation.tr("Text value") : Translation.tr("JSON value")
                        }

                        RippleButtonWithIcon {
                            materialIcon: "check"
                            mainText: Translation.tr("Apply")
                            onClicked: {
                                try {
                                    const value = settingCard.modelData.kind === "string" ? structuredValue.text : JSON.parse(structuredValue.text);
                                    root.writeValue(settingCard.modelData.path, value);
                                    root.refreshSettings();
                                } catch (error) {
                                    root.statusMessage = Translation.tr("Invalid JSON") + `: ${settingCard.modelData.path}`;
                                }
                            }
                        }

                    }

                }

            }

        }

    }

}

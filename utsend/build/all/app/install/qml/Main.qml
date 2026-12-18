import QtQuick 2.7
import Lomiri.Components 1.3
import Lomiri.Components.Popups 1.3
import Lomiri.Content 1.3
import io.thp.pyotherside 1.4

MainView {
    id: root
    objectName: "mainView"
    applicationName: "utsend.rebuilder123"
    automaticOrientation: true

    width: units.gu(45)
    height: units.gu(75)

    property string selectedFilePath: ""
    property string selectedFileName: "File not selected"
    property string localIp: "Loading..."
    property string downloadDir: ""
    property string statusText: "Waiting..."
    property real transferProgress: 0.0
    property string alertTitle: ""
    property string alertMessage: ""
    property var activeTransfer: null

    Component {
        id: alertDialogComponent
        Dialog {
            id: dialogue
            title: root.alertTitle
            text: root.alertMessage
            Button {
                text: "OK"
                color: "black"
                onClicked: PopupUtils.close(dialogue)
            }
        }
    }

    Page {
        id: mainPage
        header: PageHeader {
            visible: false
        }

        Rectangle {
            anchors.fill: parent
            color: "black"

            Column {
                anchors {
                    fill: parent
                    margins: units.gu(2.5)
                }
                spacing: units.gu(1.5)

                Label {
                    text: "UTsend"
                    font.pixelSize: units.gu(3.5)
                    font.bold: true
                    color: "white"
                    anchors.horizontalCenter: parent.horizontalCenter
                }

                Label {
                    text: "Transferring files over a local network"
                    font.pixelSize: units.gu(1.6)
                    color: "gray"
                    anchors.horizontalCenter: parent.horizontalCenter
                }

                Label {
                    text: "IP: " + root.localIp
                    font.pixelSize: units.gu(2)
                    color: "white"
                    anchors.horizontalCenter: parent.horizontalCenter
                }

                Rectangle {
                    width: parent.width
                    height: parent.height - units.gu(15)
                    color: "orange"
                    radius: units.gu(1.5)

                    Column {
                        anchors {
                            fill: parent
                            margins: units.gu(2.5)
                        }
                        spacing: units.gu(1.8)

                        Label {
                            text: "SEND FILE"
                            font.pixelSize: units.gu(2.4)
                            font.bold: true
                            color: "black"
                            anchors.horizontalCenter: parent.horizontalCenter
                        }

                        Label {
                            text: root.selectedFileName
                            font.pixelSize: units.gu(1.7)
                            color: "black"
                            elide: Text.ElideMiddle
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                        }

                        Button {
                            text: "Choose file"
                            color: "black"
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: units.gu(22)
                            onClicked: pageStack.push(pickerPage)
                        }

                        TextField {
                            id: ipField
                            placeholderText: "Recipient IP (e.g. 192.168.1.15)"
                            horizontalAlignment: Text.AlignHCenter
                            width: parent.width
                        }

                        Button {
                            text: "Send file"
                            color: "black"
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: units.gu(22)
                            onClicked: {
                                py.call("main.backend.send_file", [ipField.text, root.selectedFilePath])
                            }
                        }

                        ProgressBar {
                            width: parent.width
                            minimumValue: 0.0
                            maximumValue: 1.0
                            value: root.transferProgress
                        }

                        Label {
                            text: root.statusText
                            font.pixelSize: units.gu(1.7)
                            color: "black"
                            anchors.horizontalCenter: parent.horizontalCenter
                        }

                        Label {
                            text: "Received files:\n" + root.downloadDir
                            font.pixelSize: units.gu(1.3)
                            color: "black"
                            wrapMode: Text.WrapAnywhere
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                        }
                    }
                }
            }
        }
    }

    Page {
        id: pickerPage
        visible: false
        header: PageHeader {
            title: "Select file"
        }

        ContentPeerPicker {
            anchors {
                fill: parent
                topMargin: pickerPage.header.height
            }
            visible: parent.visible
            contentType: ContentType.All
            handler: ContentHandler.Source

            onPeerSelected: {
                peer.selectionType = ContentTransfer.Single
                root.activeTransfer = peer.request()
                root.activeTransfer.stateChanged.connect(function() {
                    if (root.activeTransfer.state === ContentTransfer.Charged) {
                        root.selectedFilePath = root.activeTransfer.items[0].url.toString()
                        var parts = root.selectedFilePath.split("/")
                        root.selectedFileName = decodeURIComponent(parts[parts.length - 1])
                        pageStack.pop()
                    }
                })
            }

            onCancelPressed: pageStack.pop()
        }
    }

    PageStack {
        id: pageStack
        Component.onCompleted: push(mainPage)
    }

    Python {
        id: py
        Component.onCompleted: {
            addImportPath(Qt.resolvedUrl("../src/"))
            setHandler("status", function(text) {
                root.statusText = text
            })
            setHandler("progress", function(val) {
                root.transferProgress = val
            })
            setHandler("alert", function(title, msg) {
                root.alertTitle = title
                root.alertMessage = msg
                PopupUtils.open(alertDialogComponent)
            })
            importModule("main", function() {
                py.call("main.backend.get_local_ip", [], function(ip) {
                    root.localIp = ip
                })
                py.call("main.backend.get_download_dir", [], function(dir) {
                    root.downloadDir = dir
                })
            })
        }
    }
}


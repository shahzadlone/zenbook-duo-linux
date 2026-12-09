// Touch mapping test for one screen: shows 4 numbered targets in turn; the user taps each.
// Prints where each touch landed (window coordinates) to stdout, so a script can tell:
// no touches at all / mirrored / rotated / correct. Times out by itself; Esc or a
// mouse click on "Close" ends it. Run: qml6 scripts/touch-test.qml -- <screen name> [seconds]
import QtQuick
import QtQuick.Window

Window {
	id: win
	property var args: Qt.application.arguments
	property string want: args.length > 1 ? args[args.length - (args[args.length-1].match(/^[0-9]+$/) ? 2 : 1)] : "eDP-1"
	property int secs: args[args.length-1].match(/^[0-9]+$/) ? parseInt(args[args.length-1]) : 60
	property int step: 0
	property var targets: [[0.15, 0.2], [0.85, 0.2], [0.85, 0.8], [0.15, 0.8]]
	color: "#202830"
	visible: true
	Component.onCompleted: {
		for (var i = 0; i < Qt.application.screens.length; i++)
			if (Qt.application.screens[i].name === want) win.screen = Qt.application.screens[i]
		console.log("SCREEN " + win.screen.name + " " + win.screen.width + "x" + win.screen.height)
		win.showFullScreen()
	}
	Timer { interval: win.secs * 1000; running: true; onTriggered: { console.log("TIMEOUT"); Qt.quit() } }
	Shortcut { sequence: "Esc"; onActivated: Qt.quit() }
	Text {
		anchors.horizontalCenter: parent.horizontalCenter; y: parent.height * 0.42
		color: "white"; font.pixelSize: 28; horizontalAlignment: Text.AlignHCenter
		text: win.step < 4 ? "Touch the circle with the number " + (win.step + 1) + " with one finger" : "Done, thank you"
	}
	Repeater {
		model: 4
		Rectangle {
			width: 110; height: 110; radius: 55
			x: win.targets[index][0] * win.width - 55; y: win.targets[index][1] * win.height - 55
			color: index === win.step ? "#3aa0ff" : "#33414f"
			Text { anchors.centerIn: parent; text: index + 1; color: "white"; font.pixelSize: 40 }
		}
	}
	Rectangle {
		width: 160; height: 60; radius: 8; color: "#55606a"
		anchors.bottom: parent.bottom; anchors.horizontalCenter: parent.horizontalCenter; anchors.bottomMargin: 30
		Text { anchors.centerIn: parent; text: "Close"; color: "white"; font.pixelSize: 24 }
		MouseArea { anchors.fill: parent; onClicked: { console.log("CLOSED"); Qt.quit() } }
	}
	MultiPointTouchArea {
		anchors.fill: parent
		mouseEnabled: false
		onPressed: (points) => {
			var p = points[0]
			var t = win.targets[Math.min(win.step, 3)]
			console.log("TOUCH target=" + (win.step + 1) + " expected=" + Math.round(t[0] * win.width) + "," + Math.round(t[1] * win.height) + " got=" + Math.round(p.x) + "," + Math.round(p.y))
			if (win.step < 4) win.step++
			if (win.step === 4) doneTimer.start()
		}
	}
	Timer { id: doneTimer; interval: 1200; onTriggered: { console.log("DONE"); Qt.quit() } }
}

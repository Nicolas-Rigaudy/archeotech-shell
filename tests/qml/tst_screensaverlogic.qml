import QtQuick
import QtTest
import "../../Services/Shell/ScreensaverLogic.js" as Logic

// Screensaver engine rules (Services/Shell/ScreensaverLogic.js).
// Run: tests/run.sh
TestCase {
    name: "ScreensaverLogic"

    function test_badSettingsFallBack() {
        compare(Logic.cardMode("takeover"), "takeover")
        compare(Logic.cardMode("banana"), "overlay")
        compare(Logic.placement("bottom-left"), "bottom-left")
        compare(Logic.placement(undefined), "center")
    }
    function test_modeWithoutCardIsOff() {
        compare(Logic.effectiveMode("takeover", false), "off")
        compare(Logic.effectiveMode("takeover", true), "takeover")
        compare(Logic.effectiveMode("off", true), "off")
    }
    function test_cardPos_data() {
        return [
            { tag: "center",       x: 450, y: 350 },
            { tag: "top-left",     x: 20,  y: 20 },
            { tag: "top",          x: 450, y: 20 },
            { tag: "right",        x: 880, y: 350 },
            { tag: "bottom-right", x: 880, y: 680 }
        ]
    }
    function test_cardPos(d) {
        var p = Logic.cardPos(d.tag, 1000, 800, 100, 100, 20)
        compare(p.x, d.x)
        compare(p.y, d.y)
    }
    function test_oversizedCardStaysCentred() {
        var p = Logic.cardPos("top-left", 1000, 800, 990, 100, 20)
        compare(p.x, 5)
        compare(p.y, 20)
    }
    function test_pointerJitterIsNotAMove() {
        verify(!Logic.moved(100, 100, 100, 100))
        verify(!Logic.moved(100, 100, 102, 103))
        verify(Logic.moved(100, 100, 106, 100))
        verify(Logic.moved(100, 100, 95, 95))
    }
    function test_animateFollowsMotionSettings() {
        verify(Logic.mayAnimate(1, false))
        verify(!Logic.mayAnimate(1, true), "reduced motion")
        verify(!Logic.mayAnimate(0, false), "animations off")
    }
}

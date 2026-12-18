package com.trungtn87.zmini.station

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class ScreenBoundaryTest {
    private val pkg = "test.sms"
    private val display = ScreenBounds(0, 0, 400, 800)
    private val content = ScreenBounds(0, 24, 400, 752)
    private val app = ScreenWindow(WindowKind.APPLICATION, 3, display, pkg)
    private val status = ScreenWindow(WindowKind.OTHER, 5, ScreenBounds(0, 0, 400, 24))
    private val navigation = status.copy(bounds = ScreenBounds(0, 752, 400, 800))

    private fun target(vararg windows: ScreenWindow) = targetBounds(pkg, windows.toList(), content)

    @Test fun keyboardBlocksEvenOutsideResizedApp() {
        val keyboard = ScreenWindow(WindowKind.INPUT_METHOD, 4, ScreenBounds(0, 500, 400, 800))
        assertNull(target(app.copy(bounds = display.copy(bottom = 500)), keyboard))
    }

    @Test fun splitScreenBlocksEvenForSamePackage() {
        val top = app.copy(bounds = display.copy(bottom = 400))
        val bottom = app.copy(bounds = display.copy(top = 400))
        assertNull(target(top, bottom))
        assertNull(target(top, bottom.copy(packageName = "test.other")))
    }

    @Test fun missingWrongOrPipWindowNeverQualifies() {
        assertNull(target())
        assertNull(target(app.copy(packageName = null)))
        assertNull(target(app.copy(packageName = "test.other")))
        assertNull(target(app.copy(pictureInPicture = true)))
        assertNull(target(app.copy(bounds = status.bounds)))
    }

    @Test fun systemBarsAreOutsideBothImageAndTapArea() {
        val bounds = requireNotNull(target(status, navigation, app))
        assertEquals(content, bounds)
        val root = node()
        assertFalse(root.allowsTap(bounds, 50, 23))
        assertFalse(root.allowsTap(bounds, 50, 752))
        assertFalse(root.allowsTap(bounds, 400, 50))
        assertTrue(root.allowsTap(bounds, 50, 24))
        assertTrue(root.allowsTap(bounds, 50, 751))
    }

    @Test fun relativeTapsIncludeCropOffsetAndStayInsideLastPixel() {
        val box = ScreenBounds(40, 80, 340, 680)
        val bounds = requireNotNull(target(app.copy(bounds = box)))
        assertEquals(40 to 80, bounds.point(0.0, 0.0))
        assertEquals(190 to 380, bounds.point(0.5, 0.5))
        assertEquals(339 to 679, bounds.point(1.0, 1.0))
        assertNull(bounds.point(-0.1, 0.0))
        assertNull(bounds.point(0.0, Double.NaN))
    }

    @Test fun cropDependsOnCaptureOriginAndRejectsPartialFrames() {
        val window = ScreenBounds(40, 0, 340, 680)
        val bounds = requireNotNull(target(app.copy(bounds = window)))
        assertEquals(ScreenBounds(40, 24, 340, 680), bounds.relativeTo(display))
        assertEquals(ScreenBounds(0, 24, 300, 680), bounds.relativeTo(window))
        assertNull(bounds.relativeTo(window.copy(right = 339)))
    }

    @Test fun notificationEvenOnePixelOverAppBlocksWholeFrame() {
        val banner = status.copy(bounds = status.bounds.copy(bottom = 25))
        assertNull(target(app, banner))
        assertNull(target(app, banner.copy(layer = app.layer)))
        assertEquals(content, target(app, banner.copy(layer = app.layer - 1)))
        assertNull(target(app, status.copy(kind = WindowKind.ACCESSIBILITY_OVERLAY)))
        assertNull(target(app, status.copy(bounds = ScreenBounds(100, 300, 320, 450))))
    }

    private fun node(
        name: String = "",
        bounds: ScreenBounds = display,
        input: Boolean = false,
        children: List<ScreenNode<String>> = emptyList(),
    ) = ScreenNode(name, bounds, input, true, children)

    @Test fun editablePasswordAndEditTextBlockTapThroughNestedOrOverlappingNodes() {
        val field = ScreenBounds(20, 100, 140, 200)
        for (input in listOf(
            isInput(true, false, null),
            isInput(false, true, "android.view.View"),
            isInput(false, false, "android.widget.EditText"),
            isInput(false, false, "test.CustomEditText"),
        )) {
            val edit = node(bounds = field, input = input, children = listOf(node(bounds = field)))
            val root = node(children = listOf(node(children = listOf(edit)), node()))
            assertFalse(root.allowsTap(content, 70, 125))
            assertTrue(root.allowsTap(content, 200, 125))
        }
    }

    @Test fun childOutsideInputParentIsStillBlocked() {
        val child = node(bounds = ScreenBounds(120, 40, 160, 80))
        val input = node(bounds = ScreenBounds(10, 40, 120, 80), input = true, children = listOf(child))
        val root = node(children = listOf(input))
        assertFalse(root.allowsTap(content, 140, 60))
        assertTrue(root.allowsTap(content, 180, 60))
    }

    @Test fun sensitiveDescendantSuppressesParentLabelAndInputSubtree() {
        val edit = node("private", input = true, children = listOf(node("inside")))
        val root = node("parent", children = listOf(node(children = listOf(edit)), node("safe")))
        assertNull(root.labelOf { error("must not read sensitive labels") })
        val visited = mutableListOf<String>()
        root.visitNonInput { visited.add(it.source) }
        assertEquals(listOf("safe"), visited)
        val safe = node(children = listOf(node(children = listOf(node("Open")))))
        assertEquals("Open", safe.labelOf { it.ifBlank { null } })
    }
}

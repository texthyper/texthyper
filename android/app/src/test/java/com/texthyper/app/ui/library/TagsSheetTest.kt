package com.texthyper.app.ui.library

import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performImeAction
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTextInput
import com.texthyper.app.data.Tag
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36])
class TagsSheetTest {
    @get:Rule val compose = createComposeRule()
    private var saved: Set<String>? = null

    @Test
    fun `done saves a tag still in the field`() {
        open(checked = setOf("history"))
        type(" essays ")
        compose.onNodeWithText("Done").performClick()
        compose.runOnIdle { assertEquals(setOf("history", "essays"), saved) }
    }

    @Test
    fun `dismissing saves a tag still in the field`() {
        open()
        type("essays")
        compose.onNode(SemanticsMatcher.keyIsDefined(SemanticsActions.Dismiss)).performSemanticsAction(SemanticsActions.Dismiss)
        compose.runOnIdle { assertEquals(setOf("essays"), saved) }
    }

    @Test
    fun `enter adds a tag and done saves it once`() {
        open()
        type("essays")
        compose.onNode(hasSetTextAction()).performImeAction()
        compose.onNodeWithText("Done").performClick()
        compose.runOnIdle { assertEquals(setOf("essays"), saved) }
    }

    @Test
    fun `done with an empty field leaves the tags alone`() {
        open(checked = setOf("history"))
        type("  ")
        compose.onNodeWithText("Done").performClick()
        compose.runOnIdle { assertEquals(setOf("history"), saved) }
    }

    private fun open(checked: Set<String> = emptySet()) {
        compose.setContent { TagsSheet(allTags = checked.map { Tag.named(it) }, initiallyChecked = checked, onDone = { saved = it }) }
    }

    private fun type(text: String) = compose.onNode(hasSetTextAction()).performTextInput(text)
}

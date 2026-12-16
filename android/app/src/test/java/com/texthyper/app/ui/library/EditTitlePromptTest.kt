package com.texthyper.app.ui.library

import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.junit4.v2.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextReplacement
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36])
class EditTitlePromptTest {
    @get:Rule val compose = createComposeRule()
    private var saved: String? = null
    private var dismissed = false

    @Test
    fun `saves the new title on one line`() {
        edit(" The Machine\nStops ")
        compose.onNodeWithText("Save").performClick()
        compose.runOnIdle {
            assertEquals("The Machine Stops", saved)
            assertTrue(dismissed)
        }
    }

    @Test
    fun `an unchanged title only closes`() {
        edit("Old title ")
        compose.onNodeWithText("Save").performClick()
        compose.runOnIdle {
            assertNull(saved)
            assertTrue(dismissed)
        }
    }

    @Test
    fun `a blank title can't be saved`() {
        edit("  ")
        compose.onNodeWithText("Save").assertIsNotEnabled()
    }

    @Test
    fun `cuts a title to what the server accepts`() {
        edit("a".repeat(600))
        compose.onNodeWithText("Save").performClick()
        compose.runOnIdle { assertEquals(500, saved?.length) }
    }

    private fun edit(text: String) {
        compose.setContent { EditTitlePrompt("Old title", onSave = { saved = it }, onDismiss = { dismissed = true }) }
        compose.onNodeWithTag("prompt-field").performTextReplacement(text)
    }
}

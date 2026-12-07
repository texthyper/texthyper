package com.texthyper.app.data

import androidx.room.Room
import androidx.test.core.app.ApplicationProvider
import java.io.File
import java.nio.file.Files
import org.junit.After
import org.junit.Before
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36])
abstract class DatabaseTest {
    protected lateinit var db: TexthyperDatabase
    protected lateinit var storage: ArticleStorage
    protected val dao get() = db.library()

    @Before
    fun openDatabase() {
        db = Room.inMemoryDatabaseBuilder(ApplicationProvider.getApplicationContext(), TexthyperDatabase::class.java)
            .allowMainThreadQueries()
            .build()
        storage = ArticleStorage(Files.createTempDirectory("articles").toFile())
    }

    @After
    fun closeDatabase() {
        db.close()
        storage.root.deleteRecursively()
    }

    protected fun File.touch() = apply { parentFile?.mkdirs(); writeText("x") }
}

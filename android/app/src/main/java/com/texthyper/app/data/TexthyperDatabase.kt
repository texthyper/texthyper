package com.texthyper.app.data

import android.content.Context
import androidx.room.AutoMigration
import androidx.room.Database
import androidx.room.Room
import androidx.room.RoomDatabase
import androidx.room.TypeConverter
import androidx.room.TypeConverters
import com.texthyper.app.api.ApiJson
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.builtins.serializer

@Database(
    entities = [Article::class, Highlight::class, Folder::class, Tag::class, PendingChange::class, SyncState::class],
    version = 3,
    autoMigrations = [AutoMigration(from = 1, to = 2), AutoMigration(from = 2, to = 3)],
)
@TypeConverters(Converters::class)
abstract class TexthyperDatabase : RoomDatabase() {
    abstract fun library(): LibraryDao

    companion object {
        fun open(context: Context): TexthyperDatabase =
            Room.databaseBuilder(context, TexthyperDatabase::class.java, "texthyper.db").build()
    }
}

class Converters {
    private val strings = ListSerializer(String.serializer())

    @TypeConverter
    fun fromList(value: List<String>): String = ApiJson.encodeToString(strings, value)

    @TypeConverter
    fun toList(value: String): List<String> = ApiJson.decodeFromString(strings, value)
}

package com.texthyper.app.api

import java.time.Instant
import java.time.format.DateTimeParseException
import kotlinx.serialization.KSerializer
import kotlinx.serialization.descriptors.PrimitiveKind
import kotlinx.serialization.descriptors.PrimitiveSerialDescriptor
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonDecoder
import kotlinx.serialization.json.JsonEncoder
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.longOrNull

val ApiJson = Json {
    ignoreUnknownKeys = true
    explicitNulls = false
    coerceInputValues = true
}

/**
 * Ids are strings on our side: server records have integer ids, records made
 * offline have `local-…` ids until they upload. Accepts `42` and `"42"`.
 */
object FlexibleIdSerializer : KSerializer<String> {
    override val descriptor: SerialDescriptor = PrimitiveSerialDescriptor("FlexibleId", PrimitiveKind.STRING)

    override fun deserialize(decoder: Decoder): String {
        if (decoder is JsonDecoder) {
            val element = decoder.decodeJsonElement()
            return (element as JsonPrimitive).content
        }
        return decoder.decodeString()
    }

    override fun serialize(encoder: Encoder, value: String) {
        val number = value.toLongOrNull()
        if (encoder is JsonEncoder && number != null) {
            encoder.encodeJsonElement(JsonPrimitive(number))
        } else {
            encoder.encodeString(value)
        }
    }
}

object InstantSerializer : KSerializer<Instant> {
    override val descriptor: SerialDescriptor = PrimitiveSerialDescriptor("Instant", PrimitiveKind.STRING)

    override fun deserialize(decoder: Decoder): Instant {
        val text = decoder.decodeString()
        return try {
            Instant.parse(text)
        } catch (_: DateTimeParseException) {
            java.time.OffsetDateTime.parse(text).toInstant()
        }
    }

    override fun serialize(encoder: Encoder, value: Instant) = encoder.encodeString(value.toString())
}

/** The sync cursor is a revision number; older fixtures sent it as a string. */
object CursorSerializer : KSerializer<Long> {
    override val descriptor: SerialDescriptor = PrimitiveSerialDescriptor("Cursor", PrimitiveKind.LONG)

    override fun deserialize(decoder: Decoder): Long {
        if (decoder is JsonDecoder) {
            val primitive = decoder.decodeJsonElement() as JsonPrimitive
            return primitive.longOrNull ?: primitive.content.toLong()
        }
        return decoder.decodeLong()
    }

    override fun serialize(encoder: Encoder, value: Long) = encoder.encodeLong(value)
}

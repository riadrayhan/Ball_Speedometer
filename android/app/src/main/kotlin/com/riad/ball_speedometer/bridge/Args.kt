package com.riad.ball_speedometer.bridge

/**
 * Typed access to a MethodChannel argument map (StandardMessageCodec: Dart int → Integer/Long,
 * double → Double, bool → Boolean, List → ArrayList, Map → HashMap). Every accessor throws
 * [IllegalArgumentException] with the key name on a missing or mistyped value; the plugin maps
 * that to the `invalidArgs` channel error.
 */
class Args private constructor(private val map: Map<*, *>) {
    fun has(key: String): Boolean = map[key] != null

    fun raw(key: String): Any? = map[key]

    fun double(key: String): Double = optDouble(key) ?: missing(key)

    fun optDouble(key: String): Double? = when (val v = map[key]) {
        null -> null
        is Number -> v.toDouble().also { require(it.isFinite()) { "'$key' must be finite, was $v" } }
        else -> wrongType(key, "a number", v)
    }

    fun int(key: String): Int = optInt(key) ?: missing(key)

    fun optInt(key: String): Int? = when (val v = map[key]) {
        null -> null
        is Int -> v
        is Long -> {
            require(v in Int.MIN_VALUE..Int.MAX_VALUE) { "'$key' out of range: $v" }
            v.toInt()
        }
        is Number -> {
            val d = v.toDouble()
            require(d.isFinite() && d == Math.rint(d) && d >= Int.MIN_VALUE && d <= Int.MAX_VALUE) {
                "'$key' must be an integer, was $v"
            }
            d.toInt()
        }
        else -> wrongType(key, "an integer", v)
    }

    fun string(key: String): String = optString(key) ?: missing(key)

    fun optString(key: String): String? = when (val v = map[key]) {
        null -> null
        is String -> v
        else -> wrongType(key, "a string", v)
    }

    fun bool(key: String): Boolean = optBool(key) ?: missing(key)

    fun optBool(key: String): Boolean? = when (val v = map[key]) {
        null -> null
        is Boolean -> v
        else -> wrongType(key, "a bool", v)
    }

    private fun missing(key: String): Nothing = throw IllegalArgumentException("missing argument '$key'")

    private fun wrongType(key: String, expected: String, v: Any): Nothing =
        throw IllegalArgumentException("'$key' must be $expected, was ${v.javaClass.simpleName}")

    companion object {
        private val EMPTY = Args(emptyMap<String, Any>())

        /** [raw] is `MethodCall.arguments`: null (no arguments) or a map. */
        fun of(raw: Any?): Args = when (raw) {
            null -> EMPTY
            is Map<*, *> -> Args(raw)
            else -> throw IllegalArgumentException("arguments must be a map, was ${raw.javaClass.simpleName}")
        }
    }
}

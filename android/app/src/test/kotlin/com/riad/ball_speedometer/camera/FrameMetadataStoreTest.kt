package com.riad.ball_speedometer.camera

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertSame
import org.junit.Test

class FrameMetadataStoreTest {
    private fun meta(ts: Long, exposure: Long = 1_000_000L) =
        FrameMetadataStore.Meta(ts, exposure, 16_666_666L, 12_000_000L, 400)

    @Test
    fun emptyStoreHasNothing() {
        val store = FrameMetadataStore()
        assertNull(store.lookup(1L))
        assertNull(store.exact(1L))
        assertNull(store.latest)
        assertEquals(0L, store.recordedCount)
    }

    @Test
    fun exactTimestampWins() {
        val store = FrameMetadataStore()
        val a = meta(100L, exposure = 1L)
        val b = meta(200L, exposure = 2L)
        store.record(a)
        store.record(b)
        assertSame(a, store.lookup(100L))
        assertSame(a, store.exact(100L))
    }

    @Test
    fun missingTimestampFallsBackToTheNewestResult() {
        val store = FrameMetadataStore()
        store.record(meta(100L))
        val newest = meta(200L, exposure = 7L)
        store.record(newest)
        assertNull(store.exact(300L))
        assertSame(newest, store.lookup(300L))
    }

    @Test
    fun lateOlderResultDoesNotReplaceTheNewest() {
        val store = FrameMetadataStore()
        val newest = meta(500L)
        store.record(newest)
        store.record(meta(400L))
        assertSame(newest, store.latest)
        assertEquals(2L, store.recordedCount)
    }

    @Test
    fun oldestEntriesAreEvictedAtCapacity() {
        val store = FrameMetadataStore(capacity = 128)
        for (i in 0 until 200) store.record(meta(i.toLong()))
        assertEquals(128, store.size)
        assertNull(store.exact(0L))
        assertNull(store.exact(71L))
        assertEquals(72L, store.exact(72L)!!.timestampNs)
        assertEquals(199L, store.exact(199L)!!.timestampNs)
        // An evicted timestamp still resolves to the newest values.
        assertEquals(199L, store.lookup(0L)!!.timestampNs)
        assertEquals(200L, store.recordedCount)
    }

    @Test
    fun clearForgetsEverything() {
        val store = FrameMetadataStore()
        store.record(meta(1L))
        store.clear()
        assertNull(store.latest)
        assertNull(store.lookup(1L))
        assertEquals(0, store.size)
        assertEquals(0L, store.recordedCount)
    }

    @Test
    fun concurrentWritersAndReadersStayConsistent() {
        val store = FrameMetadataStore(capacity = 128)
        val writer = Thread { for (i in 0 until 50_000) store.record(meta(i.toLong())) }
        val reader = Thread { repeat(50_000) { store.lookup(it.toLong()) } }
        writer.start()
        reader.start()
        writer.join()
        reader.join()
        assertEquals(128, store.size)
        assertEquals(49_999L, store.latest!!.timestampNs)
    }

    @Test(expected = IllegalArgumentException::class)
    fun capacityMustBePositive() {
        FrameMetadataStore(capacity = 0)
    }
}

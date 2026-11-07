package com.riad.ball_speedometer.engine

import com.riad.ball_speedometer.engine.sim.FlightKind
import com.riad.ball_speedometer.engine.sim.Scenario
import com.riad.ball_speedometer.engine.sim.SceneSimulator
import org.junit.AfterClass
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Locale
import kotlin.math.abs

/**
 * Release-speed accuracy over randomized 3-D camera + ball-flight simulations (fixed seeds).
 * Error = (measured release speed − true 3-D speed at the first tracked point) / truth.
 * A compact table is printed at the end; assertions are on the 95th-percentile |error|.
 */
class AccuracyMatrixTest {

    @Test
    fun bowlingOblique4MarkersHighFps() {
        for (fps in listOf(60.0, 120.0, 240.0)) {
            val stats = evaluate(bowling("bowl 4mk yaw±30", fps))
            assertP95(stats, 1.5)
        }
    }

    @Test
    fun bowlingSideOn2MarkersHighFps() {
        for (fps in listOf(60.0, 120.0, 240.0)) {
            val stats = evaluate(
                bowling("bowl 2mk yaw±0.5", fps).copy(markers = listOf(0.0, 20.12), yawDeg = -0.5..0.5),
            )
            assertP95(stats, 1.5)
        }
    }

    @Test
    fun bowlingLineOffset30cmAt20m() {
        for (fps in listOf(60.0, 120.0)) {
            val stats = evaluate(
                bowling("bowl offset0.3 D20", fps).copy(
                    distanceM = 20.0..20.0, lineOffsetM = 0.3..0.3, yawDeg = -15.0..15.0,
                ),
            )
            assertP95(stats, 3.0)
        }
    }

    /** The whole offset range of the spec (0–0.4 m, either side) at every camera distance (18–30 m). */
    @Test
    fun bowlingWithAnyLineOffset() {
        val stats = evaluate(bowling("bowl 4mk off0-0.4", 60.0).copy(lineOffsetM = 0.0..0.4))
        assertP95(stats, 3.0)
    }

    @Test
    fun bowlingAt30Fps() {
        val oblique = evaluate(bowling("bowl 4mk yaw±30", 30.0))
        assertP95(oblique, 2.0)
        val sideOn = evaluate(bowling("bowl 2mk yaw±0.5", 30.0).copy(markers = listOf(0.0, 20.12), yawDeg = -0.5..0.5))
        assertP95(sideOn, 2.0)
    }

    @Test
    fun throwsAreMeasured() {
        for (fps in listOf(60.0, 120.0)) {
            val stats = evaluate(
                Scenario(
                    name = "throw 4mk yaw±15", sport = Sport.CRICKET_THROW, flight = FlightKind.THROW, fps = fps,
                    yawDeg = -15.0..15.0, speedKmh = 60.0..120.0, launchDeg = -3.0..12.0,
                ),
            )
            assertP95(stats, 2.0)
        }
    }

    @Test
    fun footballKicksAreMeasured() {
        for (fps in listOf(60.0, 120.0, 240.0)) {
            val stats = evaluate(
                Scenario(
                    name = "kick 4mk yaw±10", sport = Sport.FOOTBALL_KICK, flight = FlightKind.KICK, fps = fps,
                    yawDeg = -10.0..10.0, speedKmh = 30.0..130.0, launchDeg = 0.0..25.0,
                ),
            )
            assertP95(stats, 2.0)
        }
    }

    // ------------------------------------------------------------------ helpers

    private fun bowling(name: String, fps: Double) = Scenario(
        name = name, sport = Sport.CRICKET_BOWLING, flight = FlightKind.BOWLING, fps = fps,
        bowlerDistractor = true,
    )

    class Stats(
        val scenario: String,
        val fps: Double,
        val runs: Int,
        val measured: Int,
        val extra: Int,
        val errors: DoubleArray,
        val releaseErrors: DoubleArray,
        val inMargin: Int,
        /** Reported ≈95 % margins, % of the measured speed. */
        val margins: DoubleArray,
    ) {
        private fun pct(q: Double): Double {
            val a = errors.map { abs(it) }.sorted()
            if (a.isEmpty()) return Double.NaN
            val pos = q * (a.size - 1)
            val lo = pos.toInt()
            val hi = minOf(lo + 1, a.size - 1)
            return a[lo] + (a[hi] - a[lo]) * (pos - lo)
        }
        val median get() = pct(0.5)
        val p95 get() = pct(0.95)
        val max get() = errors.maxOfOrNull { abs(it) } ?: Double.NaN
        val bias get() = errors.sorted().let { if (it.isEmpty()) Double.NaN else it[it.size / 2] }
        val releaseMedian get() = releaseErrors.sorted().let { if (it.isEmpty()) Double.NaN else it[it.size / 2] }
        val marginMedian get() = margins.sorted().let { if (it.isEmpty()) Double.NaN else it[it.size / 2] }
    }

    private fun evaluate(scenario: Scenario, seeds: Int = SEEDS): Stats {
        val errors = ArrayList<Double>()
        val releaseErrors = ArrayList<Double>()
        var measured = 0
        var extra = 0
        var inMargin = 0
        val margins = ArrayList<Double>()
        for (seed in 1..seeds) {
            val run = SceneSimulator.run(scenario, seed)
            val ms = run.measurements
            if (ms.isEmpty()) {
                if (VERBOSE) println("  [${scenario.name} ${scenario.fps.toInt()}fps seed $seed] no measurement: ${run.rejections.map { it.reason + ":" + it.detail }}")
                continue
            }
            measured++
            if (ms.size > 1) extra++
            val m = ms.first()
            val truth = run.truthAtFirstPointKmh(m)
            val err = (m.releaseSpeedKmh - truth) / truth * 100.0
            errors += err
            releaseErrors += (m.releaseSpeedKmh - run.truthReleaseKmh()) / run.truthReleaseKmh() * 100.0
            if (abs(m.releaseSpeedKmh - truth) <= m.errorMarginKmh) inMargin++
            margins += m.errorMarginKmh / m.releaseSpeedKmh * 100.0
            if (VERBOSE && abs(err) > 1.5) {
                println(
                    "  [${scenario.name} ${scenario.fps.toInt()}fps seed $seed] err %.2f%% truth %.1f meas %.1f pts %d bounce %s D %.1f off %.2f yaw %.1f warn %s"
                        .format(Locale.ROOT, err, truth, m.releaseSpeedKmh, m.pointsUsed, m.bounceIndex, run.distanceM, run.lineOffsetM, run.yawDeg, m.warnings),
                )
            }
        }
        val stats = Stats(
            scenario.name, scenario.fps, seeds, measured, extra, errors.toDoubleArray(), releaseErrors.toDoubleArray(),
            inMargin, margins.toDoubleArray(),
        )
        synchronized(table) { table += stats }
        return stats
    }

    private fun assertP95(stats: Stats, limitPct: Double) {
        val label = "${stats.scenario} @ ${stats.fps.toInt()} fps"
        assertTrue("$label: measured only ${stats.measured}/${stats.runs}", stats.measured >= (stats.runs * 0.95).toInt())
        assertTrue("$label: ${stats.extra} runs produced more than one measurement", stats.extra == 0)
        assertTrue("$label: p95 %.2f %% > %.2f %%".format(Locale.ROOT, stats.p95, limitPct), stats.p95 <= limitPct)
    }

    companion object {
        private const val SEEDS = 48
        private val VERBOSE = System.getProperty("engine.verbose") != null || System.getenv("ENGINE_VERBOSE") != null
        private val table = ArrayList<Stats>()

        @JvmStatic
        @AfterClass
        fun printTable() {
            val sb = StringBuilder()
            sb.append("\n==== Release-speed accuracy (error vs. true 3-D speed at the first tracked point) ====\n")
            sb.append("bias% = median signed error; relBias% = median signed error vs. the speed at the true release;\n")
            sb.append("margin% = median reported ±margin; inMargin = runs whose true error lies within the reported margin\n")
            sb.append(
                "%-22s %5s %7s %8s %7s %7s %7s %8s %8s %8s\n".format(
                    Locale.ROOT, "scenario", "fps", "meas", "median%", "p95%", "max%", "bias%", "relBias%", "margin%", "inMargin",
                ),
            )
            for (s in table) {
                sb.append(
                    "%-22s %5d %3d/%-3d %8.2f %7.2f %7.2f %7.2f %8.2f %8.2f %5d/%d\n".format(
                        Locale.ROOT, s.scenario, s.fps.toInt(), s.measured, s.runs, s.median, s.p95, s.max, s.bias,
                        s.releaseMedian, s.marginMedian, s.inMargin, s.measured,
                    ),
                )
            }
            println(sb)
        }
    }
}

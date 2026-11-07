import com.riad.ball_speedometer.engine.*;
import java.nio.file.*;
import java.util.*;

/**
 * Drives the real :engine the way FramePipeline + VideoAnalyzer do (view->buffer markers, ROI
 * bounds, detector area limits, contains() filter, events), for tools/synth/engine_e2e.py.
 *   roi <clip.txt>              -> "left top right bottom minArea maxArea ballMinPx ballMaxPx axis=.."
 *   run <clip.txt> <dets.txt>   -> measurement / rejected lines
 * clip.txt: "sport storedW storedH rotation" then one "nx ny meters" line per marker.
 * dets.txt: per frame "index timeNs global(0|1) n", then n lines "u v area w h contrast".
 */
public class EngineHarness {
    public static void main(String[] a) throws Exception {
        List<String> lines = Files.readAllLines(Paths.get(a[1]));
        String[] h = lines.get(0).trim().split("\s+");
        String sport = h[0];
        int W = Integer.parseInt(h[1]), H = Integer.parseInt(h[2]), rot = Integer.parseInt(h[3]);
        SportProfile profile = SportProfile.Companion.forSport(Sport.Companion.fromKey(sport), null);
        List<CalPoint> pts = new ArrayList<>();
        for (int i = 1; i < lines.size(); i++) {
            String[] p = lines.get(i).trim().split("\s+");
            if (p.length < 3) continue;
            Vec2 b = ViewMapping.INSTANCE.viewToBuffer(Double.parseDouble(p[0]), Double.parseDouble(p[1]), 0, 0, W, H, rot);
            pts.add(new CalPoint(b.getX(), b.getY(), Double.parseDouble(p[2])));
        }
        CalibrationResult r = PathCalibration.Companion.create(pts, GeometryKt.defaultDownVector(rot), W, H);
        if (!(r instanceof CalibrationResult.Ok)) { System.out.println("calibration-error " + ((CalibrationResult.Error) r).getCode()); return; }
        PathCalibration cal = ((CalibrationResult.Ok) r).getCalibration();
        if (a[0].equals("roi")) {
            RectD b = cal.roiBounds(profile, 2.0);
            int l = (int) Math.max(0, Math.floor(b.getLeft())), t = (int) Math.max(0, Math.floor(b.getTop()));
            int rr = (int) Math.min(W, Math.ceil(b.getRight())), bb = (int) Math.min(H, Math.ceil(b.getBottom()));
            double sMin = Double.MAX_VALUE, sMax = -Double.MAX_VALUE;
            for (CalPoint c : cal.getPoints()) { sMin = Math.min(sMin, c.getMeters()); sMax = Math.max(sMax, c.getMeters()); }
            double from = sMin - 2, to = sMax + 2, dMin = Double.MAX_VALUE, dMax = 0, mppMin = Double.MAX_VALUE;
            for (int i = 0; i < 9; i++) {
                double s = from + (to - from) * i / 8.0;
                double d = cal.ballSizePxAt(s, profile.getBallDiameterM()), m = cal.metersPerPixelAt(s);
                if (Double.isFinite(d) && d > 0) { dMin = Math.min(dMin, d); dMax = Math.max(dMax, d); }
                if (Double.isFinite(m) && m > 0) mppMin = Math.min(mppMin, m);
            }
            double blur = profile.getMaxSpeedKmh() / 3.6 * 0.002 / mppMin;
            System.out.println(l + " " + t + " " + rr + " " + bb + " " + Math.max(2, 0.15 * dMin * dMin) + " "
                + (6 * dMax * dMax + 2 * dMax * blur + 40) + " " + dMin + " " + dMax + " axis=" + cal.getAxisAngleDeg());
            return;
        }
        SpeedEngine engine = new SpeedEngine(new EngineConfig(profile, 0.5, 1200L), cal);
        List<String> det = Files.readAllLines(Paths.get(a[2]));
        TreeMap<Long, Integer> frameOfTime = new TreeMap<>();
        int i = 0, kept = 0, offered = 0;
        while (i < det.size()) {
            String[] f = det.get(i++).trim().split("\s+");
            int index = Integer.parseInt(f[0]); long ts = Long.parseLong(f[1]); boolean global = f[2].equals("1"); int n = Integer.parseInt(f[3]);
            frameOfTime.put(ts, index);
            List<Detection> ds = new ArrayList<>();
            for (int k = 0; k < n; k++) {
                String[] d = det.get(i++).trim().split("\s+");
                double u = Double.parseDouble(d[0]), v = Double.parseDouble(d[1]);
                offered++;
                if (!cal.contains(u, v, profile, 2.0)) continue;
                kept++;
                ds.add(new Detection(u, v, Double.parseDouble(d[2]), Double.parseDouble(d[3]), Double.parseDouble(d[4]), Double.parseDouble(d[5])));
            }
            report(engine.processFrame(new FrameInfo(ts, 0, 0, W, H), ds, global), frameOfTime);
        }
        report(engine.flush(), frameOfTime);
        System.out.println("detections offered " + offered + " inside ROI " + kept);
    }

    static void report(List<EngineEvent> events, TreeMap<Long, Integer> frameOfTime) {
        for (EngineEvent e : events) {
            if (e instanceof EngineEvent.MeasurementReady) {
                Measurement m = ((EngineEvent.MeasurementReady) e).getMeasurement();
                List<Long> t = m.getTrackTimesNs();
                System.out.println("measurement release=" + m.getReleaseSpeedKmh() + " first=" + frameOfTime.get(t.get(0))
                    + " last=" + frameOfTime.get(t.get(t.size() - 1)) + " points=" + m.getPointsUsed() + " fps=" + m.getFps()
                    + " conf=" + m.getConfidence() + " margin=" + m.getErrorMarginKmh() + " avg=" + m.getAverageSpeedKmh()
                    + " bounce=" + m.getBounceIndex() + " warnings=" + m.getWarnings());
            } else if (e instanceof EngineEvent.Rejected) {
                EngineEvent.Rejected rj = (EngineEvent.Rejected) e;
                System.out.println("rejected " + rj.getReason() + " " + rj.getDetail());
            }
        }
    }
}

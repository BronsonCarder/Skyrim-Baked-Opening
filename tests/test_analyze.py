import csv
import tempfile
import unittest
from pathlib import Path
from tools.analyze import analyze, NUMERIC


class CaptureTest(unittest.TestCase):
    def test_valid_and_truncated(self):
        with tempfile.TemporaryDirectory() as temp:
            p = Path(temp)
            (p / "metadata.txt").write_text("schema=1\nend_reason=manual_stop\nframes=2\nrows=2\n")
            (p / "frames.csv").write_text(
                "frame,elapsed_us,mq101_stage,player_ready,row_count,sample_cost_us\n"
                "0,1,10,1,1,100\n1,50001,20,1,1,200\n")
            (p / "references.csv").write_text("ref_id,editor_id,name\n20,Cart,Cart\n")
            with (p / "samples.csv").open("w", newline="") as f:
                writer = csv.writer(f)
                writer.writerow(["frame", "ref_id", "cell_id", "worldspace_id", *NUMERIC])
                for i in range(2):
                    values = [0.0] * len(NUMERIC)
                    values[NUMERIC.index("root_x")] = i * 5
                    writer.writerow([i, 20, 1, 2, *values])
            result = analyze(p)
            self.assertTrue(result["valid"])
            self.assertEqual(result["median_interval_ms"], 50)
            self.assertEqual(result["moving_tracks"][0]["distance"], 5)
            (p / "metadata.txt").write_text("schema=1\n")
            self.assertFalse(analyze(p)["valid"])


if __name__ == "__main__":
    unittest.main()

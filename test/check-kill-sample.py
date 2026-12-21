"""The kill sweep's sample (slice M3c7) judged on fake trips: which points run, and each end check.

test/check-e2e.py's sweep runs a trip killed after its k-th point for each
k a sample selects (`kill_points`), and ends at the first k past the trip's
points, which runs whole (`sweep`). Here RUN_AT is a fake of a trip with a
known count of points: it records each k and answers as the real one does,
None for a kill, the count for a whole run. No server, no Emacs.
"""

import importlib.util
from pathlib import Path
import unittest

HERE = Path(__file__).resolve().parent
SPEC = importlib.util.spec_from_file_location('check_e2e', HERE / 'check-e2e.py')
E2E = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(E2E)


def trip(points, report=None):
    """A fake trip of POINTS kill points: (RUN_AT, the ks it was asked to run).
    REPORT, when given, is what its whole run says it passed instead of POINTS."""
    asked = []

    def run_at(k):
        asked.append(k)
        return None if k <= points else (points if report is None else report)
    return run_at, asked


def selected(points, sample, offset):
    """The kill points SAMPLE from OFFSET selects of a trip of POINTS, worked out by hand."""
    return [k for k in range(1, points + 1) if k > offset and (k - 1 - offset) % sample == 0]


class SampleTests(unittest.TestCase):
    def test_a_sample_of_one_runs_every_point_then_the_whole_trip(self):
        run_at, asked = trip(7)
        self.assertEqual(E2E.sweep(run_at), (7, 7, [1, 2, 3, 4, 5, 6, 7]))
        self.assertEqual(asked, [1, 2, 3, 4, 5, 6, 7, 8])

    def test_a_sample_runs_exactly_the_points_its_n_and_offset_select(self):
        for points in (1, 2, 3, 10, 102):
            for sample in (s for s in (1, 2, 3, 7) if s <= points):
                for offset in range(sample):
                    run_at, asked = trip(points)
                    ran, passed, killed = E2E.sweep(run_at, sample, offset)
                    want = selected(points, sample, offset)
                    self.assertEqual((killed, ran, passed), (want, len(want), points),
                                     (points, sample, offset))
                    # The one past them runs whole, and nothing else does.
                    self.assertEqual(asked, want + [want[-1] + sample], (points, sample, offset))

    def test_the_offsets_of_a_sample_share_out_every_point_once(self):
        points, sample = 102, 3
        runs = [E2E.sweep(trip(points)[0], sample, offset)[2] for offset in range(sample)]
        self.assertEqual(sorted(k for run in runs for k in run), list(range(1, points + 1)))

    def test_the_first_point_run_is_the_offset_plus_one(self):
        self.assertEqual([next(E2E.kill_points(3, offset)) for offset in range(3)], [1, 2, 3])
        points = E2E.kill_points(4, 2)
        self.assertEqual([next(points) for _ in range(4)], [3, 7, 11, 15])

    def test_a_sample_out_of_range_is_refused(self):
        for sample, offset in ((0, 0), (3, 3), (3, -1), (1, 1)):
            with self.assertRaises(ValueError):
                next(E2E.kill_points(sample, offset))

    def test_a_whole_run_that_passed_more_points_than_its_k_fails(self):
        for sample, report in ((1, 8), (3, 11), (1, 6), (3, 6)):
            # A trip of 7: the sample of 1 ends at k 8, of 3 at 10 (from offset 0, after
            # 7); a whole run past it, or short of the last k killed, is no end.
            run_at, _ = trip(7, report)
            with self.assertRaises(AssertionError, msg=(sample, report)):
                E2E.sweep(run_at, sample, 0)

    def test_a_sample_of_one_ends_at_the_points_exactly(self):
        # Every point ran: the whole run's count is the last k killed, as before the sample.
        run_at, _ = trip(7, 6)
        with self.assertRaises(AssertionError):
            E2E.sweep(run_at, 1, 0)

    def test_a_sample_past_a_trip_s_points_is_refused_in_words(self):
        # The review of slice M3c7: no kill point ran (the first k past the trip's two
        # points), or one ran (k 1, then 6 past them): either way the words name the
        # sample and the points, not "no kill point ran".
        for sample, offset in ((5, 4), (5, 0), (3, 2)):
            run_at, _ = trip(2)
            with self.assertRaises(AssertionError) as caught:
                E2E.sweep(run_at, sample, offset)
            self.assertIn(f'KILL_SAMPLE={sample} is more than the trip\'s 2 kill points',
                          str(caught.exception), (sample, offset))

    def test_a_sample_the_size_of_the_trip_runs(self):
        run_at, _ = trip(3)
        self.assertEqual(E2E.sweep(run_at, 3, 2), (1, 3, [3]))

    def test_each_sampled_trip_has_an_offset_of_its_own(self):
        chosen = iter([2, 0, 1])
        self.assertEqual(E2E.trip_samples((None, 'trash', 'merge'), 3,
                                          chooser=lambda sample, offset: next(chosen)),
                         [(None, 3, 2), ('trash', 3, 0), ('merge', 3, 1)])

    def test_an_offset_given_holds_for_every_sampled_trip(self):
        self.assertEqual(E2E.trip_samples((None, 'trash', 'merge'), 3, 1),
                         [(None, 3, 1), ('trash', 3, 1), ('merge', 3, 1)])

    def test_the_merge_trip_sampled_alone_leaves_the_others_whole(self):
        self.assertEqual(E2E.trip_samples((None, 'trash', 'merge'), 3, 2, 'merge'),
                         [(None, 1, 0), ('trash', 1, 0), ('merge', 3, 2)])

    def test_the_words_name_the_values_that_run_it_again(self):
        self.assertEqual(E2E.sample_words(3, 1), 'KILL_SAMPLE=3 KILL_OFFSET=1')

    def test_an_offset_not_given_is_chosen_from_the_sample(self):
        self.assertEqual({E2E.chosen_offset(3) for _ in range(200)}, {0, 1, 2})
        self.assertEqual({E2E.chosen_offset(1) for _ in range(20)}, {0})
        self.assertEqual(E2E.chosen_offset(3, 2), 2)


if __name__ == '__main__':
    unittest.main()

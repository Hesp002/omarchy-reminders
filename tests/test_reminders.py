import datetime as dt, importlib.util, os, pathlib, tempfile, unittest
from importlib.machinery import SourceFileLoader
from unittest import mock

tmp = tempfile.TemporaryDirectory()
os.environ["XDG_DATA_HOME"] = tmp.name + "/data"
os.environ["XDG_CONFIG_HOME"] = tmp.name + "/config"
path = str(pathlib.Path(__file__).parent.parent / "bin/reminders")
loader = SourceFileLoader("reminders", path)
r = importlib.util.module_from_spec(importlib.util.spec_from_loader("reminders", loader))
loader.exec_module(r)
OK = mock.Mock(returncode=0, stdout="active\n")


class When(unittest.TestCase):
    def day(self, text):
        return r.parse_when(text)

    def test_defaults_to_ten(self):
        self.assertEqual(self.day("tomorrow").time(), dt.time(10))

    def test_relative_and_friendly_forms(self):
        self.assertAlmostEqual((self.day("in 2 hours") - dt.datetime.now()).total_seconds(), 7200, delta=5)
        self.assertEqual(self.day("tomorrow at 2pm").time(), dt.time(14))

    def test_every_weekday_and_date_is_in_the_future(self):
        now = dt.datetime.now()
        for t in ["monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday", "jan 5", "dec 1", "1/5"]:
            self.assertTrue(now < self.day(t) <= now + dt.timedelta(days=367), t)

    def test_rejects(self):
        for text, code in [("", "when"), ("blah", "when"), ("yesterday", "past"), ("2020-01-01", "past")]:
            with self.assertRaisesRegex(r.Failure, code):
                self.day(text)


class Store(unittest.TestCase):
    def setUp(self):
        r.STORE.unlink(missing_ok=True)

    def test_add_and_remove(self):
        with mock.patch.object(r, "systemctl", return_value=OK):
            item = r.add("  Try <b>it</b>\n now ", "tomorrow", link="https://example.com/?a=b")
            unit = r.UNITS / r.timer(item["id"])
            self.assertIn("OnCalendar=" + item["at"], unit.read_text())
            self.assertEqual(r.state()["items"][0]["title"], "Try <b>it</b> now")
            self.assertTrue(r.state()["items"][0]["armed"])
            r.remove(item["id"])
            self.assertFalse(unit.exists())
            self.assertEqual(r.load(), [])

    def test_failed_schedule_adds_nothing(self):
        with mock.patch.object(r, "systemctl", return_value=mock.Mock(returncode=1, stdout="")):
            with self.assertRaisesRegex(r.Failure, "schedule"):
                r.add("x", "tomorrow")
        self.assertEqual(r.load(), [])

    def test_bad_links(self):
        for link in ["file:///etc/passwd", "javascript:x", "https://a b"]:
            with self.assertRaisesRegex(r.Failure, "link"):
                r.add("x", "tomorrow", link=link)

    def test_corrupt_store_is_kept(self):
        r.DATA.mkdir(parents=True, exist_ok=True)
        r.STORE.write_text("{broken")
        with self.assertRaisesRegex(r.Failure, "store"):
            r.add("x", "tomorrow")
        self.assertEqual(r.STORE.read_text(), "{broken")

    def test_fire_escapes_markup_and_opens_link(self):
        with mock.patch.object(r, "systemctl", return_value=OK):
            item = r.add("t", "tomorrow", body="<img src=x>", link="https://example.com")
            with mock.patch.object(r.subprocess, "run", return_value=mock.Mock(returncode=0, stdout="open\n")) as run:
                r.fire(item["id"])
        calls = [c.args[0] for c in run.call_args_list]
        self.assertIn("&lt;img src=x&gt;\nhttps://example.com", calls[-2])
        self.assertEqual(calls[-1], ["xdg-open", "https://example.com"])
        self.assertTrue(r.load()[0]["fired"])


if __name__ == "__main__":
    unittest.main()

#!/usr/bin/env python3
"""Unit tests for test/verify-references.py, with no network.

The fetch function is replaced by one that answers from the recorded responses
in test/fixtures/crossref/ (Crossref and OpenAlex, trimmed to the fields the
verifier reads). Each test writes a references.md with one entry and runs the
verifier on it.
"""

import http.server
import importlib.util
import json
import os
import shutil
import tempfile
import threading
import time
import unittest
from unittest import mock

HERE = os.path.dirname(os.path.abspath(__file__))
FIX = os.path.join(HERE, "fixtures", "crossref")
spec = importlib.util.spec_from_file_location("verify_references", os.path.join(HERE, "verify-references.py"))
vr = importlib.util.module_from_spec(spec)
spec.loader.exec_module(vr)

CROSSREF = "https://api.crossref.org/works/"
OPENALEX = "https://api.openalex.org/works/doi:"


def load(name):
    with open(os.path.join(FIX, name), encoding="utf-8") as f:
        return json.load(f)


ROUTES = {
    CROSSREF + "10.3389/fpsyg.2019.03087": (200, "match.json"),
    CROSSREF + "10.3102/0034654316689306": (200, "corrigendum.json"),
    CROSSREF + "10.1016/S0140-6736%2897%2911096-0": (200, "retracted.json"),
    CROSSREF + "10.30476/jamp.2018.41014": (404, None),
    OPENALEX + "10.30476/jamp.2018.41014": (200, "openalex-only.json"),
    CROSSREF + "10.9999/missing": (404, None),
    OPENALEX + "10.9999/missing": (404, None),
    CROSSREF + "10.9999/offline": (0, None),
}

WISNIEWSKI = ("- [Assessment-8] Wisniewski, B. et al. (2020). The Power of Feedback Revisited: "
              "A Meta-Analysis. *Frontiers in Psychology*. doi:10.3389/fpsyg.2019.03087. T1")


def fake_fetch(url):
    status, name = ROUTES.get(url, (500, None))
    return status, (load(name) if name else None)


class VerifyReferencesTest(unittest.TestCase):

    def setUp(self):
        self.root = tempfile.mkdtemp(prefix="idstack-test-verify-")
        os.makedirs(os.path.join(self.root, "evidence"))

    def tearDown(self):
        shutil.rmtree(self.root)

    def run_on(self, entry):
        with open(os.path.join(self.root, "evidence", "references.md"), "w", encoding="utf-8") as f:
            f.write("## Domain 5: Test\n\n" + entry + "\n")
        return vr.verify(self.root, fetch=fake_fetch, pause=0)

    def test_matching_entry_with_truncated_title_passes(self):
        # The record title adds "of Educational Feedback Research"; the entry stops before it.
        self.assertEqual(self.run_on(WISNIEWSKI), ([], [], []))

    def test_wrong_year_fails(self):
        problems, _, _ = self.run_on(WISNIEWSKI.replace("(2020)", "(2015)"))
        self.assertEqual(len(problems), 1)
        self.assertIn("year 2015 is not a record year [2020]", problems[0])

    def test_wrong_first_author_fails(self):
        problems, _, _ = self.run_on(WISNIEWSKI.replace("Wisniewski, B.", "Hattie, J."))
        self.assertEqual(len(problems), 1)
        self.assertIn("first author is 'Wisniewski'", problems[0])

    def test_wrong_title_fails(self):
        problems, _, _ = self.run_on(WISNIEWSKI.replace("The Power of Feedback Revisited", "The Power of Feedback"))
        self.assertEqual(len(problems), 1)
        self.assertIn("title does not match", problems[0])

    def test_correction_notice_passes(self):
        entry = ("- [Assessment-26] Adesope, O.O. et al. (2017). Rethinking the Use of Tests: A Meta-Analysis "
                 "of Practice Testing. *Review of Educational Research*. doi:10.3102/0034654316689306. T1")
        self.assertEqual(self.run_on(entry)[0], [])

    def test_retraction_fails(self):
        entry = ("- [Assessment-90] Wakefield, A.J. et al. (1998). RETRACTED: Ileal-lymphoid-nodular hyperplasia. "
                 "*The Lancet*. doi:10.1016/S0140-6736(97)11096-0. T4")
        problems, _, _ = self.run_on(entry)
        self.assertEqual(problems, ["references.md:3 [Assessment-90]: the record has a retraction notice"])

    def test_crossref_404_uses_openalex(self):
        entry = ("- [Evaluation-3] Gandomkar, R. (2018). Comparing Kirkpatrick's original and new model with CIPP "
                 "evaluation model (letter). *JAMP*. doi:10.30476/jamp.2018.41014. T5")
        self.assertEqual(self.run_on(entry), ([], [], []))

    def test_doi_found_nowhere_fails(self):
        problems, errors, _ = self.run_on(WISNIEWSKI.replace("10.3389/fpsyg.2019.03087", "10.9999/missing"))
        self.assertEqual(errors, [])
        self.assertIn("not found in Crossref or OpenAlex", problems[0])

    def test_network_failure_is_an_error_not_a_problem(self):
        problems, errors, _ = self.run_on(WISNIEWSKI.replace("10.3389/fpsyg.2019.03087", "10.9999/offline"))
        self.assertEqual(problems, [])
        self.assertIn("lookup failed", errors[0])

    def test_url_and_isbn_entries_are_skipped(self):
        entry = ("- [Access-5] Burgstahler, S.E. (Ed.) (2015). Universal Design in Higher Education. "
                 "*Harvard Education Press* (book). isbn:978-1-61250-817-7. T5")
        problems, errors, skipped = self.run_on(entry)
        self.assertEqual((problems, errors), ([], []))
        self.assertEqual(len(skipped), 1)

    def test_no_entries_fails(self):
        problems, _, _ = self.run_on("")
        self.assertIn("no '- [Code-N]' entries found", problems[-1])

    def test_concurrent_ordering_is_deterministic(self):
        entries = "\n".join([
            WISNIEWSKI.replace("(2020)", "(2015)"),
            ("- [Assessment-90] Wakefield, A.J. et al. (1998). RETRACTED: Ileal-lymphoid-nodular hyperplasia. "
             "*The Lancet*. doi:10.1016/S0140-6736(97)11096-0. T4"),
            WISNIEWSKI.replace("[Assessment-8]", "[Assessment-9]").replace("10.3389/fpsyg.2019.03087", "10.9999/missing"),
            WISNIEWSKI.replace("[Assessment-8]", "[Assessment-10]").replace("10.3389/fpsyg.2019.03087", "10.9999/offline"),
            ("- [Access-5] Burgstahler, S.E. (Ed.) (2015). Universal Design in Higher Education. "
             "*Harvard Education Press* (book). isbn:978-1-61250-817-7. T5"),
        ])
        delays = {
            "10.3389/fpsyg.2019.03087": 0.08,
            "10.1016/S0140-6736%2897%2911096-0": 0.04,
            "10.9999/missing": 0.01,
            "10.9999/offline": 0.0,
        }

        def slow_fetch(url):
            for key, delay in delays.items():
                if key in url and delay:
                    time.sleep(delay)
                    break
            return fake_fetch(url)

        with open(os.path.join(self.root, "evidence", "references.md"), "w", encoding="utf-8") as f:
            f.write("## Domain 5: Test\n\n" + entries + "\n")
        problems, errors, skipped = vr.verify(self.root, fetch=slow_fetch, pause=0, max_workers=4)
        self.assertEqual(len(problems), 3)
        self.assertIn("references.md:3 [Assessment-8]", problems[0])
        self.assertIn("references.md:4 [Assessment-90]", problems[1])
        self.assertIn("references.md:5 [Assessment-9]", problems[2])
        self.assertEqual(len(errors), 1)
        self.assertIn("references.md:6 [Assessment-10]", errors[0])
        self.assertEqual(len(skipped), 1)
        self.assertIn("references.md:7 [Access-5]", skipped[0])

    def test_duplicate_dois_are_fetched_once_and_compared_per_entry(self):
        calls = []
        lock = threading.Lock()

        def counting_fetch(url):
            with lock:
                calls.append(url)
            return fake_fetch(url)

        entries = "\n".join([
            WISNIEWSKI,
            WISNIEWSKI.replace("[Assessment-8]", "[Design-8]").replace("(2020)", "(2015)"),
        ])
        with open(os.path.join(self.root, "evidence", "references.md"), "w", encoding="utf-8") as f:
            f.write("## Domain 5: Test\n\n" + entries + "\n")
        problems, errors, skipped = vr.verify(self.root, fetch=counting_fetch, pause=0, max_workers=4)
        self.assertEqual(calls, [CROSSREF + "10.3389/fpsyg.2019.03087"])
        self.assertEqual(errors, [])
        self.assertEqual(skipped, [])
        self.assertEqual(len(problems), 1)
        self.assertIn("references.md:4 [Design-8]", problems[0])
        self.assertIn("year 2015 is not a record year [2020]", problems[0])

    def test_pause_zero_does_not_sleep(self):
        entries = "\n".join([
            WISNIEWSKI,
            ("- [Assessment-26] Adesope, O.O. et al. (2017). Rethinking the Use of Tests: A Meta-Analysis "
             "of Practice Testing. *Review of Educational Research*. doi:10.3102/0034654316689306. T1"),
        ])
        with open(os.path.join(self.root, "evidence", "references.md"), "w", encoding="utf-8") as f:
            f.write("## Domain 5: Test\n\n" + entries + "\n")
        with mock.patch.object(vr.time, "sleep") as sleep_mock:
            problems, errors, skipped = vr.verify(self.root, fetch=fake_fetch, pause=0, max_workers=2)
        self.assertEqual((problems, errors, skipped), ([], [], []))
        sleep_mock.assert_not_called()

    def test_keep_alive_reuse_reconnect_redirect_and_retry_after(self):
        state = {
            "accepted": 0,
            "requests": 0,
            "headers": [],
            "drop_next": False,
            "retry_hits": 0,
        }
        state_lock = threading.Lock()

        class CountingServer(http.server.ThreadingHTTPServer):
            allow_reuse_address = True

            def get_request(self):
                sock, addr = super().get_request()
                with state_lock:
                    state["accepted"] += 1
                return sock, addr

        class Handler(http.server.BaseHTTPRequestHandler):
            protocol_version = "HTTP/1.1"

            def log_message(self, fmt, *args):
                return

            def do_GET(self):
                with state_lock:
                    state["requests"] += 1
                    state["headers"].append({
                        "user-agent": self.headers.get("User-Agent"),
                        "accept": self.headers.get("Accept"),
                        "connection": self.headers.get("Connection"),
                    })
                    should_drop = state["drop_next"]
                    if should_drop:
                        state["drop_next"] = False

                if should_drop:
                    # Simulate server dropping an idle keep-alive socket without sending a response.
                    self.close_connection = True
                    return

                if self.path == "/redirect":
                    self.send_response(302)
                    self.send_header("Location", "/ok")
                    self.send_header("Content-Length", "0")
                    self.end_headers()
                    return

                if self.path == "/retry-after":
                    with state_lock:
                        state["retry_hits"] += 1
                        hit = state["retry_hits"]
                    if hit == 1:
                        self.send_response(429)
                        self.send_header("Retry-After", "0")
                        self.send_header("Content-Length", "0")
                        self.end_headers()
                        return

                body = json.dumps({"ok": True, "path": self.path}).encode("utf-8")
                self.send_response(200)
                self.send_header("Content-Type", "application/json")
                self.send_header("Content-Length", str(len(body)))
                if self.path == "/close":
                    self.send_header("Connection", "close")
                    self.close_connection = True
                self.end_headers()
                self.wfile.write(body)

        server = CountingServer(("127.0.0.1", 0), Handler)
        port = server.server_address[1]
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        base = "http://127.0.0.1:%d" % port
        try:
            vr.close_http_connections()

            # Three sequential requests on one thread should reuse a single TCP connection.
            for i in range(3):
                status, data = vr.http_fetch("%s/ok?i=%d" % (base, i))
                self.assertEqual(status, 200)
                self.assertEqual(data["ok"], True)
            self.assertEqual(state["accepted"], 1)
            self.assertEqual(state["headers"][0]["user-agent"], vr.USER_AGENT)
            self.assertEqual(state["headers"][0]["accept"], "application/json")
            self.assertEqual((state["headers"][0]["connection"] or "").lower(), "keep-alive")

            # Server drops the pooled socket (RemoteDisconnected); client must reconnect and succeed.
            with state_lock:
                state["drop_next"] = True
            status, data = vr.http_fetch(base + "/after-drop")
            self.assertEqual(status, 200)
            self.assertEqual(data["path"], "/after-drop")
            self.assertEqual(state["accepted"], 2)

            # Redirect should follow to /ok and keep using the pooled connection.
            status, data = vr.http_fetch(base + "/redirect")
            self.assertEqual(status, 200)
            self.assertEqual(data["path"], "/ok")
            self.assertEqual(state["accepted"], 2)

            # Retry-After: 0 on HTTP 429 should retry without sleeping 5 s and succeed.
            with mock.patch.object(vr.time, "sleep") as sleep_mock:
                status, data = vr.http_fetch(base + "/retry-after")
            self.assertEqual(status, 200)
            self.assertEqual(data["path"], "/retry-after")
            sleep_mock.assert_called_once_with(0.0)

            # Server Connection: close should drop the socket so the next request opens a new one.
            status, _ = vr.http_fetch(base + "/close")
            self.assertEqual(status, 200)
            accepted_before = state["accepted"]
            status, _ = vr.http_fetch(base + "/after-close")
            self.assertEqual(status, 200)
            self.assertEqual(state["accepted"], accepted_before + 1)
        finally:
            vr.close_http_connections()
            server.shutdown()
            server.server_close()
            thread.join(timeout=5)

    def test_rate_limiter_spaces_requests_per_host(self):
        limiter = vr._HostRateLimiter(0.05)
        sleeps = []
        now = [100.0]

        def fake_monotonic():
            return now[0]

        def fake_sleep(delay):
            sleeps.append(round(delay, 4))

        with mock.patch.object(vr.time, "monotonic", side_effect=fake_monotonic), \
                mock.patch.object(vr.time, "sleep", side_effect=fake_sleep):
            limiter.wait("api.crossref.org")
            limiter.wait("api.crossref.org")
            limiter.wait("api.crossref.org")
            limiter.wait("api.openalex.org")
        self.assertEqual(sleeps, [0.05, 0.1])


if __name__ == "__main__":
    unittest.main()

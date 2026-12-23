#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
import contextlib
import io
import json
import unittest
import urllib.parse
from unittest import mock

import sonar_issues as si

ISSUE = {"severity": "MAJOR", "rule": "rust:S1", "component": "p:crates/a.rs", "line": 7, "message": "Too long."}
HOTSPOT = {"vulnerabilityProbability": "HIGH", "ruleKey": "rust:S2", "component": "p:tools/b.py", "message": "Look."}


class Service:
    def __init__(self, issues=(), hotspots=()):
        self.lists = {"issues": list(issues), "hotspots": list(hotspots)}
        self.queries = []

    def __call__(self, url, timeout):
        parts = urllib.parse.urlsplit(url)
        query = dict(urllib.parse.parse_qsl(parts.query))
        name = parts.path.split("/")[2]
        self.queries.append((parts.path, query))
        first = (int(query["p"]) - 1) * int(query["ps"])
        found = self.lists[name]
        body = {"paging": {"total": len(found)}, name: found[first:first + int(query["ps"])]}
        return io.BytesIO(json.dumps(body).encode())


def run(service, scope=None):
    out = io.StringIO()
    with mock.patch.object(si.urllib.request, "urlopen", service), contextlib.redirect_stdout(out):
        code = si.main("p", scope or {"branch": "main"})
    return code, out.getvalue()


class SonarIssues(unittest.TestCase):
    def test_a_clean_project_passes(self):
        self.assertEqual(run(Service()), (0, "0 open issues, 0 hotspots to review\n"))

    def test_an_issue_alone_fails_and_names_its_place(self):
        code, out = run(Service(issues=[ISSUE]))
        self.assertEqual(code, 1)
        self.assertRegex(out, r"^ISSUE +MAJOR +rust:S1 +crates/a\.rs:7  Too long\.\n1 open issues, 0 hotspots")

    def test_a_hotspot_alone_fails_even_without_a_line(self):
        code, out = run(Service(hotspots=[HOTSPOT]))
        self.assertEqual(code, 1)
        self.assertRegex(out, r"^HOTSPOT +HIGH +rust:S2 +tools/b\.py:-  Look\.\n0 open issues, 1 hotspots")

    def test_every_page_is_read(self):
        for count, pages in ((si.PAGE_SIZE, 1), (si.PAGE_SIZE + 1, 2)):
            service = Service(issues=[ISSUE] * count)
            self.assertIn(f"{count} open issues", run(service)[1])
            self.assertEqual([q["p"] for path, q in service.queries if "issues" in path],
                             [str(page + 1) for page in range(pages)])

    def test_only_unresolved_findings_of_the_scope_are_asked_for(self):
        service = Service()
        run(service, {"pullRequest": "12"})
        (issues_path, issues), (hotspots_path, hotspots) = service.queries
        self.assertEqual((issues_path, hotspots_path), ("/api/issues/search", "/api/hotspots/search"))
        self.assertEqual((issues["componentKeys"], issues["resolved"], issues["pullRequest"]), ("p", "false", "12"))
        self.assertEqual((hotspots["projectKey"], hotspots["status"], hotspots["pullRequest"]), ("p", "TO_REVIEW", "12"))


if __name__ == "__main__":
    unittest.main()

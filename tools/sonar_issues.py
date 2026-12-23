#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
import json
import os
import sys
import urllib.parse
import urllib.request

HOST = "https://sonarcloud.io"
PAGE_SIZE = 500


def fetch(path, params):
    with urllib.request.urlopen(f"{HOST}/api/{path}?{urllib.parse.urlencode(params)}", timeout=60) as response:
        return json.load(response)


def fetch_all(path, params, list_name):
    items = []
    page = 1
    while True:
        data = fetch(path, {**params, "ps": PAGE_SIZE, "p": page})
        items += data[list_name]
        if page * PAGE_SIZE >= data["paging"]["total"] or not data[list_name]:
            return items
        page += 1


def line(kind, level, rule, item):
    place = item["component"].split(":", 1)[-1]
    return f"{kind:<7} {level:<8} {rule:<24} {place}:{item.get('line', '-')}  {item['message']}"


def main(project, scope):
    issues = fetch_all("issues/search", {"componentKeys": project, "resolved": "false", **scope}, "issues")
    hotspots = fetch_all("hotspots/search", {"projectKey": project, "status": "TO_REVIEW", **scope}, "hotspots")
    for issue in issues:
        print(line("ISSUE", issue["severity"], issue["rule"], issue))
    for hotspot in hotspots:
        print(line("HOTSPOT", hotspot["vulnerabilityProbability"], hotspot["ruleKey"], hotspot))
    print(f"{len(issues)} open issues, {len(hotspots)} hotspots to review")
    return 1 if issues or hotspots else 0


if __name__ == "__main__":
    scope, value = os.environ["SONAR_SCOPE"].split("=", 1)
    sys.exit(main(os.environ["SONAR_PROJECT"], {scope: value}))

#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
import unittest

import no_comments as nc


def found(path, text):
    return [text[s:e] for s, e in nc.offences(path, text)]


class Rust(unittest.TestCase):
    def test_line_doc_and_block_comments_found(self):
        text = "//! crate\n/// item\nfn f() {} // tail\n/* a /* nested */ b */\nfn g() {}\n"
        self.assertEqual(found("a.rs", text), ["//! crate", "/// item", "// tail", "/* a /* nested */ b */"])

    def test_strings_chars_and_lifetimes_hide_nothing(self):
        text = 'fn f<\'a>(x: &\'a str) -> char { let _ = "//"; let _ = r#"/* " */"#; let _ = b"//"; \'"\' }\n'
        self.assertEqual(found("a.rs", text), [])

    def test_comment_after_char_literal_found(self):
        self.assertEqual(found("a.rs", "let c = '\"'; // x\n"), ["// x"])

    def test_slash_after_block_is_division_in_rust(self):
        self.assertEqual(found("a.rs", "let n = { 4 } / 2; // half\n"), ["// half"])

    def test_spdx_only_on_first_line(self):
        text = "// SPDX-License-Identifier: GPL-3.0-or-later\n// SPDX-License-Identifier: MIT\n"
        self.assertEqual(found("a.rs", text), ["// SPDX-License-Identifier: MIT"])

    def test_bare_nosonar_kept_explained_one_found(self):
        text = "a(); // NOSONAR\nb(); // NOSONAR: why\n"
        self.assertEqual(found("a.rs", text), ["// NOSONAR: why"])

    def test_safety_section_is_rust_only(self):
        self.assertEqual(found("a.js", "/// # Safety\n/// x\npub unsafe fn f() {}\n"), ["/// # Safety", "/// x"])

    def test_safety_section_kept_only_above_pub_unsafe_fn(self):
        kept = "/// # Safety\n/// `p` is live.\npub unsafe fn f(p: *mut u8) {}\n"
        self.assertEqual(found("a.rs", kept), [])
        self.assertEqual(found("a.rs", "/// # Safety\n/// `p` is live.\npub fn f() {}\n"), ["/// # Safety", "/// `p` is live."])
        exported = '/// # Safety\n/// C runtime calls it.\n#[no_mangle]\npub unsafe extern "C" fn main() {}\n'
        self.assertEqual(found("a.rs", exported), [])
        self.assertEqual(found("a.rs", "/// Says what.\n/// # Safety\n/// x\npub unsafe fn f() {}\n"), ["/// Says what."])


class Qml(unittest.TestCase):
    def test_lupdate_source_text_kept(self):
        text = 'Label {\n    //% "Copy"\n    text: qsTrId("copy") // id\n}\n'
        self.assertEqual(found("A.qml", text), ["// id"])

    def test_regex_literal_is_no_comment(self):
        text = 'var x = s.replace(/\\/+$/, "")\nvar y = a / b // half\nvar z = /[/]/.test(s)\n'
        self.assertEqual(found("a.js", text), ["// half"])
        self.assertEqual(found("a.js", "var r = s.split(/\\/\\//)\n"), [])

    def test_escaped_quote_stays_in_string(self):
        self.assertEqual(found("a.js", 'var s = "a\\" // no"; // yes\n'), ["// yes"])

    def test_slashes_in_regex_class(self):
        self.assertEqual(found("a.js", "var r = /[///]/\n"), [])

    def test_single_quotes_are_strings_in_js(self):
        self.assertEqual(found("a.js", "var u = 'http://x'\n"), [])

    def test_lupdate_marker_is_js_only(self):
        self.assertEqual(found("a.rs", '//% "x"\n'), ['//% "x"'])


class Hash(unittest.TestCase):
    def test_shell(self):
        text = '#!/bin/sh\n# SPDX-License-Identifier: GPL-3.0-or-later\necho "a # b" $# ${#x} # tail\n# full\n'
        self.assertEqual(found("a.sh", text), ["# tail", "# full"])

    def test_escaped_quote_in_hash_string(self):
        self.assertEqual(found("a.toml", 'a = "x\\" # no" # yes\n'), ["# yes"])

    def test_shell_escaped_quote(self):
        self.assertEqual(found("a.sh", "echo \\' # x\n"), ["# x"])

    def test_shell_heredoc_body_is_data(self):
        text = "cat <<EOF\na\n# not a comment\nEOF\n# comment\n"
        self.assertEqual(found("a.sh", text), ["# comment"])

    def test_shell_heredoc_ends_at_its_whole_word(self):
        for start, end in (("<<'END-X'", "END-X"), ("<<\\EOF", "EOF"), ('<<-"E.F"', "\tE.F"), ("$((1)) <<EOF", "EOF")):
            text = f"cat {start}\n# data\n{end}\n# comment\n"
            self.assertEqual(found("a.sh", text), ["# comment"], start)

    def test_shell_here_string_and_shift_open_no_heredoc(self):
        for line in ('cat <<<word', 'cat <<<"word"', "cat <<< 'word'", "n=$((1 << 20))", "n=$((n<<2))", "n=$((1 << bits))"):
            self.assertEqual(found("a.sh", f"{line}\n# comment\n"), ["# comment"], line)

    def test_shebang_only_on_first_line(self):
        self.assertEqual(found("a.sh", "echo\n#!/bin/sh\n"), ["#!/bin/sh"])

    def test_yaml_and_toml(self):
        text = 'a: "x # y"\nb: c#d\nuses: x@abc # v1\n'
        self.assertEqual(found("w.yml", text), ["# v1"])
        self.assertEqual(found("C.toml", "# top\nk = 'a # b'\n"), ["# top"])
        self.assertEqual(found("C.toml", 'k = "a \\" # b"\n'), [])

    def test_version_beside_a_pinned_action_kept(self):
        pin = "uses: a/b/c@" + "0123456789" * 4
        path = ".github/workflows/w.yml"
        self.assertEqual(found(path, f"      - {pin} # v1.2.3\n        {pin} # v4\n"), [])
        self.assertEqual(found(path, f"      - {pin} # v1.2.3, why\n"), ["# v1.2.3, why"])
        self.assertEqual(found(path, f"      - {pin} # latest\n"), ["# latest"])
        for reference in ("v1", "0123abc"):
            self.assertEqual(found(path, f"      - uses: a/b@{reference} # v1.2.3\n"), ["# v1.2.3"], reference)
        self.assertEqual(found(path, "timeout-minutes: 5 # v1\n"), ["# v1"])
        self.assertEqual(found("w.yml", f"{pin} # v1.2.3\n"), ["# v1.2.3"])

    def test_makefile(self):
        self.assertEqual(found("Makefile", "a:\n\techo $$# x\n# note\n"), ["# note"])

    def test_full_line_formats(self):
        self.assertEqual(found("x.spec", "Name: a\n# note\nURL: b#c\n"), ["# note"])

    def test_python_comments_and_docstrings(self):
        text = '"""Module."""\ndef f():\n    """Doc."""\n    return "# no"  # yes\n'
        self.assertEqual(found("a.py", text), ['"""Module."""', '"""Doc."""', "# yes"])


class Strip(unittest.TestCase):
    def test_comment_lines_go_without_leaving_gaps(self):
        text = "fn a() {\n    // why\n    b();\n}\n\n// about c\n\nfn c() {} // tail\n"
        self.assertEqual(nc.strip("a.rs", text), "fn a() {\n    b();\n}\n\nfn c() {}\n")

    def test_no_blank_line_left_at_block_edges(self):
        self.assertEqual(nc.strip("a.rs", "fn a() {\n    // x\n\n    b();\n}\n"), "fn a() {\n    b();\n}\n")
        self.assertEqual(nc.strip("a.rs", "fn a() {\n    b();\n\n    // x\n}\n"), "fn a() {\n    b();\n}\n")

    def test_blank_lines_away_from_comments_stay(self):
        self.assertEqual(nc.strip("a.rs", "fn a() {\n\n    b(); // x\n}\n"), "fn a() {\n\n    b();\n}\n")

    def test_trailing_blank_lines_collapse(self):
        self.assertEqual(nc.strip("a.rs", "x(); // c\n\n\n"), "x();\n")

    def test_block_comment_with_code_after_it(self):
        self.assertEqual(nc.strip("a.rs", "x(/* one */);\n/* two\n   lines */ y();\n"), "x();\n y();\n")

    def test_header_line_keeps_only_spdx(self):
        text = "// SPDX-License-Identifier: GPL-3.0-or-later Says what.\n// More.\nimport QtQuick 2.6\n"
        self.assertEqual(nc.strip("A.qml", text), "// SPDX-License-Identifier: GPL-3.0-or-later\nimport QtQuick 2.6\n")

    def test_nosonar_keeps_marker_only(self):
        self.assertEqual(nc.strip("a.rs", "f(); // NOSONAR: blocking pool\n"), "f(); // NOSONAR\n")

    def test_stripped_text_passes_check(self):
        text = "// SPDX-License-Identifier: MIT\n/// doc\nfn f() {\n    // x\n}\n"
        self.assertEqual(found("a.rs", nc.strip("a.rs", text)), [])


class Scope(unittest.TestCase):
    def test_third_party_excluded(self):
        paths = list(nc.tracked())
        self.assertIn("Makefile", paths)
        self.assertIn("tools/no_comments.py", paths)
        self.assertFalse([p for p in paths if p.startswith("third_party/")])

    def test_fixtures_docs_and_catalogues_excluded(self):
        for path in ("crates/a/tests/fixtures/x.sh", "doc/x.sh", "store/x.sh", "translations/x.js"):
            self.assertFalse(nc.checked(path), path)
        self.assertTrue(nc.checked("tools/x.sh"))

    def test_unknown_formats_unchecked(self):
        self.assertIsNone(nc.language("doc/README.md"))
        self.assertIsNone(nc.language("a.json"))


if __name__ == "__main__":
    unittest.main()

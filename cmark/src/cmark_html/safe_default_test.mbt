///|
test "render defaults to omitting raw HTML" {
  for
    case in [
      ("<script>alert(1)</script>", "<!--CommonMark HTML block omitted-->\n"),
      (
        "before <img src=x onerror=alert(1)> after", "<p>before <!--CommonMark raw HTML omitted--> after</p>\n",
      ),
    ] {
    let (input, expected) = case
    assert_eq(@cmark_html.render(input), expected)
    assert_eq(@cmark_html.render(input), @cmark_html.render(safe=true, input))
  }
}

///|
test "render defaults to removing unsafe link and image destinations" {
  for
    destination in [
      "javascript:alert(1)", "JaVaScRiPt:alert(1)", "javascript&#58;alert(1)", "vbscript:msgbox(1)",
      "file:///tmp/test", "data:text/html,test",
    ] {
    let link = "[link](\{destination})"
    assert_eq(@cmark_html.render(link), "<p><a href=\"\">link</a></p>\n")
    assert_eq(@cmark_html.render(link), @cmark_html.render(safe=true, link))
    assert_eq(
      @cmark_html.render("![image](\{destination})"),
      "<p><img src=\"\" alt=\"image\" ></p>\n",
    )
  }
}

///|
test "render safe false preserves explicit HTML and link opt in" {
  assert_eq(
    @cmark_html.render(safe=false, "<script>alert(1)</script>"),
    "<script>alert(1)</script>\n",
  )
  assert_eq(
    @cmark_html.render(safe=false, "before <img src=x onerror=alert(1)> after"),
    "<p>before <img src=x onerror=alert(1)> after</p>\n",
  )
  for destination in ["javascript:alert(1)", "vbscript:msgbox(1)"] {
    assert_eq(
      @cmark_html.render(safe=false, "[link](\{destination})"),
      "<p><a href=\"\{destination}\">link</a></p>\n",
    )
  }
}

///|
test "render safe default preserves ordinary Markdown" {
  for
    destination in ["https://example.com", "/relative", "mailto:a@example.com"] {
    assert_eq(
      @cmark_html.render("[link](\{destination}) **😀** `<script>`"),
      "<p><a href=\"\{destination}\">link</a> <strong>😀</strong> <code>&lt;script&gt;</code></p>\n",
    )
  }
}

///|
test "autolink respects safe=true and safe=false (#205)" {
  assert_eq(
    @cmark_html.render(safe=true, "<javascript:alert(1)>"),
    "<p><a href=\"\">javascript:alert(1)</a></p>\n",
  )
  assert_eq(
    @cmark_html.render(safe=false, "<javascript:alert(1)>"),
    "<p><a href=\"javascript:alert(1)\">javascript:alert(1)</a></p>\n",
  )
}

///|
test "heading BlockHeadingId is HTML-escaped and percent-encoded (#207)" {
  let heading = @cmark.BlockHeading::new(
    level=1,
    id=Some(Id("x\" onclick=\"alert(1)")),
    @cmark.Inline::Text(@cmark.Node::new("Title")),
  )
  let doc = @cmark.Doc::new(@cmark.Block::Heading(@cmark.Node::new(heading)))
  assert_eq(
    @cmark_html.from_doc(safe=true, doc),
    "<h1 id=\"x&quot; onclick=&quot;alert(1)\"><a class=\"anchor\" aria-hidden=\"true\" href=\"#x%22%20onclick=%22alert(1)\"></a>Title</h1>\n",
  )
}

///|
test "multiline link labels with 1-char continuation lines and trailing newlines (#203)" {
  assert_eq(
    @cmark_html.render(safe=false, "[foo\na\nbar]: /url\n\n[foo a bar]\n"),
    "<p><a href=\"/url\">foo a bar</a></p>\n",
  )
  assert_eq(
    @cmark_html.render(safe=false, "[foo\n]\n\n[foo]: /url\n"),
    "<p><a href=\"/url\">foo\n</a></p>\n",
  )
  assert_eq(
    @cmark_html.render(safe=false, "[foo\n]: /url\n\n[foo]\n"),
    "<p><a href=\"/url\">foo</a></p>\n",
  )
}

///|
test "double-backslash before delimiter in tables and footnotes (#204)" {
  assert_eq(
    @cmark_html.render(
      safe=true,
      strict=false,
      "| a | b |\n| - | - |\n| foo\\\\| bar |\n",
    ),
    "<div role=\"region\"><table>\n<tr>\n<th>a</th>\n<th>b</th>\n</tr>\n<tr>\n<td>foo\\</td>\n<td>bar</td>\n</tr>\n</table></div>",
  )
  let fn_html = @cmark_html.render(
    safe=true,
    strict=false,
    "See [^a\\\\].\n\n[^a\\\\]: note\n",
  )
  assert_eq(fn_html.contains("role=\"doc-endnotes\""), true)
  assert_eq(fn_html.contains("role=\"doc-noteref\""), true)
}

///|
test "nested footnotes render transitively without dropping definitions (#206)" {
  let html = @cmark_html.render(
    safe=true,
    strict=false,
    "See [^1].\n\n[^1]: Refers to [^2].\n[^2]: Nested note.\n",
  )
  assert_eq(html.contains("<li id=\"fn-1\">"), true)
  assert_eq(html.contains("<li id=\"fn-2\">"), true)
  assert_eq(html.contains("Nested note."), true)
}

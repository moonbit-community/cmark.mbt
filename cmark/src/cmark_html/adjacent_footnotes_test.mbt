// Regression tests for adjacent footnote references (#194) and try_link_def token stack handling.

///|
test "adjacent footnote references render as separate superscript links (#194)" {
  let src =
    #|Statement[^1][^2].
    #|
    #|[^1]: First source.
    #|[^2]: Second source.
  inspect(
    @cmark_html.render(safe=false, strict=false, src),
    content=(
      #|<p>Statement<sup><a href="#fn-1" id="ref-1-fn-1" role="doc-noteref" class="fn-label">[1]</a></sup><sup><a href="#fn-2" id="ref-1-fn-2" role="doc-noteref" class="fn-label">[2]</a></sup>.</p>
      #|<section role="doc-endnotes"><ol>
      #|<li id="fn-1">
      #|<p>First source.</p>
      #|<span><a href="#ref-1-fn-1" role="doc-backlink" class="fn-label">↩︎︎</a></span></li><li id="fn-2">
      #|<p>Second source.</p>
      #|<span><a href="#ref-1-fn-2" role="doc-backlink" class="fn-label">↩︎︎</a></span></li></ol></section>
      #|
    ),
  )
}

///|
test "chained and repeated adjacent footnote references (#194)" {
  let src =
    #|A[^1][^2][^3] and B[^1][^1].
    #|
    #|[^1]: One.
    #|[^2]: Two.
    #|[^3]: Three.
  inspect(
    @cmark_html.render(safe=false, strict=false, src),
    content=(
      #|<p>A<sup><a href="#fn-1" id="ref-1-fn-1" role="doc-noteref" class="fn-label">[1]</a></sup><sup><a href="#fn-2" id="ref-1-fn-2" role="doc-noteref" class="fn-label">[2]</a></sup><sup><a href="#fn-3" id="ref-1-fn-3" role="doc-noteref" class="fn-label">[3]</a></sup> and B<sup><a href="#fn-1" id="ref-2-fn-1" role="doc-noteref" class="fn-label">[1]</a></sup><sup><a href="#fn-1" id="ref-3-fn-1" role="doc-noteref" class="fn-label">[1]</a></sup>.</p>
      #|<section role="doc-endnotes"><ol>
      #|<li id="fn-1">
      #|<p>One.</p>
      #|<span><a href="#ref-1-fn-1" role="doc-backlink" class="fn-label">↩︎︎<sup>1</sup></a><a href="#ref-2-fn-1" role="doc-backlink" class="fn-label">↩︎︎<sup>2</sup></a><a href="#ref-3-fn-1" role="doc-backlink" class="fn-label">↩︎︎<sup>3</sup></a></span></li><li id="fn-2">
      #|<p>Two.</p>
      #|<span><a href="#ref-1-fn-2" role="doc-backlink" class="fn-label">↩︎︎</a></span></li><li id="fn-3">
      #|<p>Three.</p>
      #|<span><a href="#ref-1-fn-3" role="doc-backlink" class="fn-label">↩︎︎</a></span></li></ol></section>
      #|
    ),
  )
}

///|
test "adjacent defined and undefined footnote markers do not merge (#194)" {
  let src =
    #|First[^1][^undef], second[^undef][^2], empty[^][^2].
    #|
    #|[^1]: One.
    #|[^2]: Two.
  inspect(
    @cmark_html.render(safe=false, strict=false, src),
    content=(
      #|<p>First<sup><a href="#fn-1" id="ref-1-fn-1" role="doc-noteref" class="fn-label">[1]</a></sup>[^undef], second[^undef]<sup><a href="#fn-2" id="ref-1-fn-2" role="doc-noteref" class="fn-label">[2]</a></sup>, empty[^]<sup><a href="#fn-2" id="ref-2-fn-2" role="doc-noteref" class="fn-label">[2]</a></sup>.</p>
      #|<section role="doc-endnotes"><ol>
      #|<li id="fn-1">
      #|<p>One.</p>
      #|<span><a href="#ref-1-fn-1" role="doc-backlink" class="fn-label">↩︎︎</a></span></li><li id="fn-2">
      #|<p>Two.</p>
      #|<span><a href="#ref-1-fn-2" role="doc-backlink" class="fn-label">↩︎︎<sup>1</sup></a><a href="#ref-2-fn-2" role="doc-backlink" class="fn-label">↩︎︎<sup>2</sup></a></span></li></ol></section>
      #|
    ),
  )
}

///|
test "footnote references adjacent to links, empty brackets, inline urls, and explicit text refs (#194)" {
  let src =
    #|Shortcut[^1][foo], inline[^1][click](https://example.com), empty[^1][], url[^1](https://example.com), custom [text][^1], escaped [\^1][^2].
    #|
    #|[^1]: One.
    #|
    #|[^2]: Two.
    #|
    #|[foo]: https://foo.example
  inspect(
    @cmark_html.render(safe=false, strict=false, src),
    content=(
      #|<p>Shortcut<sup><a href="#fn-1" id="ref-1-fn-1" role="doc-noteref" class="fn-label">[1]</a></sup><a href="https://foo.example">foo</a>, inline<sup><a href="#fn-1" id="ref-2-fn-1" role="doc-noteref" class="fn-label">[1]</a></sup><a href="https://example.com">click</a>, empty<sup><a href="#fn-1" id="ref-3-fn-1" role="doc-noteref" class="fn-label">[1]</a></sup>[], url<a href="https://example.com">^1</a>, custom <a href="#fn-1" id="ref-4-fn-1" role="doc-noteref">text</a>, escaped <a href="#fn-2" id="ref-1-fn-2" role="doc-noteref">^1</a>.</p>
      #|<section role="doc-endnotes"><ol>
      #|<li id="fn-1">
      #|<p>One.</p>
      #|<span><a href="#ref-1-fn-1" role="doc-backlink" class="fn-label">↩︎︎<sup>1</sup></a><a href="#ref-2-fn-1" role="doc-backlink" class="fn-label">↩︎︎<sup>2</sup></a><a href="#ref-3-fn-1" role="doc-backlink" class="fn-label">↩︎︎<sup>3</sup></a><a href="#ref-4-fn-1" role="doc-backlink" class="fn-label">↩︎︎<sup>4</sup></a></span></li><li id="fn-2">
      #|<p>Two.</p>
      #|<span><a href="#ref-1-fn-2" role="doc-backlink" class="fn-label">↩︎︎</a></span></li></ol></section>
      #|
    ),
  )
}

///|
test "strict mode and regular LinkDefs with caret labels preserve CommonMark full reference links (#194)" {
  let strict_src =
    #|[^1][^2]
    #|
    #|[^1]: /one
    #|[^2]: /two
  inspect(
    @cmark_html.render(safe=false, strict=true, strict_src),
    content=(
      #|<p><a href="/two">^1</a></p>
      #|
    ),
  )
  // Multiline link definitions remain LinkDefs even when strict=false.
  let linkdef_src =
    #|[^1][^2]
    #|
    #|[^1
    #|]: /one
    #|[^2
    #|]: /two
  inspect(
    @cmark_html.render(safe=false, strict=false, linkdef_src),
    content=(
      #|<p><a href="/two">^1</a></p>
      #|
    ),
  )
  // LinkDef [^1] followed by FootnoteDef [^2] stays a link followed by a footnote.
  let mixed_src =
    #|[^1][^2]
    #|
    #|[^1
    #|]: /one
    #|
    #|[^2]: Footnote two.
  inspect(
    @cmark_html.render(safe=false, strict=false, mixed_src),
    content=(
      #|<p><a href="/one">^1</a><sup><a href="#fn-2" id="ref-1-fn-2" role="doc-noteref" class="fn-label">[1]</a></sup></p>
      #|<section role="doc-endnotes"><ol>
      #|<li id="fn-2">
      #|<p>Footnote two.</p>
      #|<span><a href="#ref-1-fn-2" role="doc-backlink" class="fn-label">↩︎︎</a></span></li></ol></section>
      #|
    ),
  )
}

///|
test "case-folded and nested adjacent footnotes (#194)" {
  let src =
    #|Outer[^Foo][^BAR].
    #|
    #|[^foo]: Nested[^a][^b].
    #|[^bar]: Bar.
    #|[^a]: Alpha.
    #|[^b]: Beta.
  inspect(
    @cmark_html.render(safe=false, strict=false, src),
    content=(
      #|<p>Outer<sup><a href="#fn-foo" id="ref-1-fn-foo" role="doc-noteref" class="fn-label">[1]</a></sup><sup><a href="#fn-bar" id="ref-1-fn-bar" role="doc-noteref" class="fn-label">[2]</a></sup>.</p>
      #|<section role="doc-endnotes"><ol>
      #|<li id="fn-a">
      #|<p>Alpha.</p>
      #|<span><a href="#ref-1-fn-a" role="doc-backlink" class="fn-label">↩︎︎</a></span></li><li id="fn-b">
      #|<p>Beta.</p>
      #|<span><a href="#ref-1-fn-b" role="doc-backlink" class="fn-label">↩︎︎</a></span></li><li id="fn-bar">
      #|<p>Bar.</p>
      #|<span><a href="#ref-1-fn-bar" role="doc-backlink" class="fn-label">↩︎︎</a></span></li><li id="fn-foo">
      #|<p>Nested<sup><a href="#fn-a" id="ref-1-fn-a" role="doc-noteref" class="fn-label">[3]</a></sup><sup><a href="#fn-b" id="ref-1-fn-b" role="doc-noteref" class="fn-label">[4]</a></sup>.</p>
      #|<span><a href="#ref-1-fn-foo" role="doc-backlink" class="fn-label">↩︎︎</a></span></li></ol></section>
      #|
    ),
  )
}

///|
test "collapsed reference links and multiline fallback preserve following tokens" {
  let src =
    #|[foo][][bar]
    #|
    #|[foo][](https://a.com)
    #|
    #|[foo][*a*
    #|*b*
    #|
    #|[foo]: https://foo.example
    #|[bar]: https://bar.example
  inspect(
    @cmark_html.render(safe=false, strict=true, src),
    content=(
      #|<p><a href="https://foo.example">foo</a><a href="https://bar.example">bar</a></p>
      #|<p><a href="https://foo.example">foo</a>(https://a.com)</p>
      #|<p><a href="https://foo.example">foo</a>[<em>a</em>
      #|<em>b</em></p>
      #|
    ),
  )
}

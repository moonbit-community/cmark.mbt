///|
let renderer_tokens : Array[String] = [
  "hello", "world", " ", "\n", "\n\n", "# ", "> ", "- ", "*", "**", "`code`", "[a](https://example.com)",
  "中文", "🚀",
]

///|
#derive(Debug, Shrink)
struct RenderDocInput {
  tokens : Array[String]
}

///|
impl @quickcheck.Arbitrary for RenderDocInput with fn arbitrary(size, rs) {
  let max_len = if size < 1 { 1 } else if size > 14 { 14 } else { size }
  let len = rs
    .next_uint(limit=(max_len + 1).reinterpret_as_uint())
    .reinterpret_as_int()
  let tokens : Array[String] = []
  let pool = renderer_tokens.length().reinterpret_as_uint()
  for _ in 0..<len {
    tokens.push(renderer_tokens[rs.next_uint(limit=pool).reinterpret_as_int()])
  }
  { tokens, }
}

///|
fn plain_renderer() -> @cmark_renderer.Renderer {
  @cmark_renderer.Renderer::new(
    doc=(c, d) => {
      c.block(d.block)
      true
    },
    block=(c, b) => {
      match b {
        Paragraph({ v, .. }) => {
          c.string("<p>")
          c.inline(v.inline)
          c.string("</p>")
        }
        Heading({ v, .. }) => {
          c.string("<h>")
          c.inline(v.inline)
          c.string("</h>")
        }
        Blocks({ v, .. }) =>
          for child in v {
            c.block(child)
          }
        BlockQuote({ v, .. }) => {
          c.string("<blockquote>")
          c.block(v.block)
          c.string("</blockquote>")
        }
        List({ v, .. }) =>
          for item in v.items {
            c.block(item.v.block)
          }
        _ => c.string("[block]")
      }
      true
    },
    inline=(c, i) => {
      match i {
        Text({ v, .. }) => c.string(v)
        Inlines({ v, .. }) =>
          for child in v {
            c.inline(child)
          }
        Emphasis({ v, .. }) | StrongEmphasis({ v, .. }) => c.inline(v.inline)
        Link({ v, .. }) | Image({ v, .. }) => c.inline(v.text)
        _ => c.string("[inline]")
      }
      true
    },
  )
}

///|
test "quickcheck: Renderer::compose satisfies identity, associativity, precedence, and buffer equivalence" {
  @quickcheck.check(
    (input : RenderDocInput) => {
      let doc = @cmark.Doc::from_string(input.tokens.join(""))
      let base = plain_renderer()
      let empty = @cmark_renderer.Renderer::new()
      let override_text = @cmark_renderer.Renderer::new(inline=(c, i) => {
        match i {
          Text({ v, .. }) => {
            c.string("[\{v}]")
            true
          }
          _ => false
        }
      })
      let override_heading = @cmark_renderer.Renderer::new(block=(c, b) => {
        match b {
          Heading({ v, .. }) => {
            c.string("<H>")
            c.inline(v.inline)
            c.string("</H>")
            true
          }
          _ => false
        }
      })
      let r_base = base.doc_to_string(doc) catch { _ => return false }
      let r_left_id = empty.compose(base).doc_to_string(doc) catch {
          _ => return false
        }
      let r_right_id = base.compose(empty).doc_to_string(doc) catch {
          _ => return false
        }
      let assoc1 = base
        .compose(override_text)
        .compose(override_heading)
        .doc_to_string(doc) catch {
          _ => return false
        }
      let assoc2 = base
        .compose(override_text.compose(override_heading))
        .doc_to_string(doc) catch {
          _ => return false
        }
      let buf = StringBuilder()
      base.buffer_add_doc(buf, doc) catch {
        _ => return false
      }
      r_base == r_left_id &&
      r_base == r_right_id &&
      assoc1 == assoc2 &&
      buf.to_string() == r_base
    },
    count=200,
    seed=20260510,
  )
}

///|
test "quickcheck: empty Renderer raises RenderError on unhandled doc, block, or inline" {
  @quickcheck.check(
    (input : RenderDocInput) => {
      let doc = @cmark.Doc::from_string(input.tokens.join(""))
      let empty = @cmark_renderer.Renderer::new()
      let failed = try {
        ignore(empty.doc_to_string(doc))
        false
      } catch {
        @cmark_renderer.RenderError(_) => true
        _ => false
      }
      failed
    },
    count=100,
    seed=20260511,
  )
}

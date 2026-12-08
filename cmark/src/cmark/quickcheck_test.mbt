///|
let info_string_fragments : Array[String] = [
  "", " ", "  ", "\n", "moonbit", "js", "c++", "a=1", "title=\"x\"", "中文", "🚀",
  "👨‍👩‍👧", "\u{0000}", "`", "~",
]

///|
#derive(Debug, Shrink)
struct InfoStringInput {
  tokens : Array[String]
}

///|
impl @quickcheck.Arbitrary for InfoStringInput with fn arbitrary(size, rs) {
  let max_len = if size < 1 { 1 } else if size > 10 { 10 } else { size }
  let len = rs
    .next_uint(limit=(max_len + 1).reinterpret_as_uint())
    .reinterpret_as_int()
  let tokens : Array[String] = []
  let pool_len = info_string_fragments.length().reinterpret_as_uint()
  for _ in 0..<len {
    if rs.next_uint(limit=6) == 0 {
      tokens.push(@quickcheck.Arbitrary::arbitrary(5, rs))
    } else {
      let idx = rs.next_uint(limit=pool_len).reinterpret_as_int()
      tokens.push(info_string_fragments[idx])
    }
  }
  { tokens, }
}

///|
fn is_ascii_whitespace_no_tab(c : Char) -> Bool {
  // Tab ('\t') is currently not treated as ASCII whitespace; tracked in #199.
  c == ' ' || c == '\n' || c == '\r' || c == '\u{000B}' || c == '\u{000C}'
}

///|
test "quickcheck: CodeBlock::language_of_info_string splits cleanly without panicking" {
  @quickcheck.check(
    (input : InfoStringInput) => {
      let raw = input.tokens.join("").replace_all(old="\t", new=" ")
      match @cmark.CodeBlock::language_of_info_string(raw) {
        None =>
          raw.is_empty() || is_ascii_whitespace_no_tab(raw.get_char(0).unwrap())
        Some((lang, rem)) => {
          guard !lang.is_empty() else { return false }
          for ch in lang {
            if is_ascii_whitespace_no_tab(ch) || ch == '\u{0000}' {
              return false
            }
          }
          if !rem.is_empty() {
            let first = rem.get_char(0).unwrap()
            if first == ' ' || first == '\t' {
              return false
            }
          }
          true
        }
      }
    },
    count=300,
    seed=20260430,
  )
}

///|
let unsafe_schemes : Array[String] = [
  "javascript:", "JavaScript:", "JAVASCRIPT:", "vbscript:", "VbScript:", "file:",
  "FILE:", "data:text/html,", "DATA:text/plain,", "data:image/svg+xml,",
]

///|
let safe_prefixes : Array[String] = [
  "https://example.com/", "http://example.com/", "mailto:user@example.com", "/relative/path/",
  "#section-", "data:image/png;base64,", "data:image/gif,", "data:image/jpeg;base64,",
  "data:image/webp,",
]

///|
#derive(Debug, Shrink)
struct UrlCase {
  kind : Int32
  suffix : String
}

///|
impl @quickcheck.Arbitrary for UrlCase with fn arbitrary(size, rs) {
  let max_suffix = if size < 1 { 1 } else if size > 16 { 16 } else { size }
  {
    kind: rs.next_positive_int(),
    suffix: @quickcheck.Arbitrary::arbitrary(max_suffix, rs),
  }
}

///|
test "quickcheck: InlineLink::is_unsafe enforces scheme rules and never panics" {
  @quickcheck.check(
    (input : UrlCase) => {
      // Arbitrary raw string must never panic.
      ignore(@cmark.InlineLink::is_unsafe(input.suffix))
      let safe_suffix = input.suffix
        .replace_all(old=",", new="")
        .replace_all(old=";", new="")
      let bad_scheme = unsafe_schemes[input.kind % unsafe_schemes.length()]
      guard @cmark.InlineLink::is_unsafe(bad_scheme + safe_suffix) else {
        return false
      }
      let good_prefix = safe_prefixes[input.kind % safe_prefixes.length()]
      !@cmark.InlineLink::is_unsafe(good_prefix + safe_suffix)
    },
    count=300,
    seed=20260431,
  )
}

///|
let ast_tokens : Array[String] = [
  "Hello", "WORLD", "a", "123", " ", "  ", "\t", "\n", "\n\n", "# ", "## ", "> ",
  "- ", "1. ", "- [x] ", "*", "**", "_", "`code`", "~~del~~", "$x+y$", "[link](https://example.com)",
  "![img](a.png)", "[^1]", "[^1]: note\n", "| a | b |\n| --- | --- |\n| 1 | 2 |\n",
  "```\ncode\n```\n", "中文", "🚀", "\\", "&amp;", "\u{0000}",
]

///|
#derive(Debug, Shrink)
struct AstDoc {
  tokens : Array[String]
}

///|
impl @quickcheck.Arbitrary for AstDoc with fn arbitrary(size, rs) {
  let max_len = if size < 1 { 1 } else if size > 24 { 24 } else { size }
  let len = rs
    .next_uint(limit=(max_len + 1).reinterpret_as_uint())
    .reinterpret_as_int()
  let tokens : Array[String] = []
  let pool_len = ast_tokens.length().reinterpret_as_uint()
  for _ in 0..<len {
    if rs.next_uint(limit=12) == 0 {
      tokens.push(@quickcheck.Arbitrary::arbitrary(5, rs))
    } else {
      let idx = rs.next_uint(limit=pool_len).reinterpret_as_int()
      tokens.push(ast_tokens[idx])
    }
  }
  { tokens, }
}

///|
fn count_nodes(doc : @cmark.Doc) -> (Int32, Int32)? {
  let blocks : Ref[Int32] = Ref(0)
  let inlines : Ref[Int32] = Ref(0)
  let folder : @cmark.Folder[Unit] = @cmark.Folder::new(
    block=(_, _, _) => {
      blocks.val += 1
      Default
    },
    inline=(_, _, _) => {
      inlines.val += 1
      Default
    },
  )
  folder.fold_doc((), doc) catch {
    _ => return None
  }
  Some((blocks.val, inlines.val))
}

///|
test "quickcheck: identity Mapper preserves AST node counts" {
  @quickcheck.check(
    (input : AstDoc) => {
      let src = input.tokens.join("")
      let doc = @cmark.Doc::from_string(
        src,
        strict=false,
        locs=true,
        layout=true,
        cjk_friendly=true,
        heading_auto_ids=true,
        math_delimiters=Both,
      )
      let mapped = @cmark.Mapper::new().map_doc(doc)
      match (count_nodes(doc), count_nodes(mapped)) {
        (Some(a), Some(b)) => a == b
        _ => false
      }
    },
    count=200,
    seed=20260432,
  )
}

///|
test "quickcheck: Inline::id is deterministic and contains no blanks, NULs, or ASCII uppercase" {
  @quickcheck.check(
    (input : AstDoc) => {
      let src = input.tokens.join("")
      let doc = @cmark.Doc::from_string(
        src,
        strict=false,
        cjk_friendly=true,
        math_delimiters=Both,
      )
      let folder : @cmark.Folder[Bool] = @cmark.Folder::new(inline=(
        _,
        ok,
        inline,
      ) => {
        if !ok {
          return Fold(false)
        }
        let id1 = inline.id()
        let id2 = inline.id()
        if id1 != id2 {
          return Fold(false)
        }
        for ch in id1 {
          if ch == ' ' ||
            ch == '\t' ||
            ch == '\u{0000}' ||
            (ch >= 'A' && ch <= 'Z') {
            return Fold(false)
          }
        }
        Default
      })
      folder.fold_doc(true, doc) catch {
        _ => false
      }
    },
    count=200,
    seed=20260433,
  )
}

///|
test "quickcheck: Seq operations match Array semantics" {
  @quickcheck.check(
    (arr : Array[Int32]) => {
      let seq = @cmark.Seq::from_array(arr)
      guard seq.length() == arr.length() && seq.is_empty() == arr.is_empty() else {
        return false
      }
      guard seq.to_array() == arr else { return false }
      for i = 0; i < arr.length(); i = i + 1 {
        if seq.get(i) != Some(arr[i]) {
          return false
        }
      }
      guard seq.get(-1) == None && seq.get(arr.length()) == None else {
        return false
      }
      let mapped = seq.map(x => x + 1).to_array()
      let expected_mapped = arr.map(x => x + 1)
      guard mapped == expected_mapped else { return false }
      let fwd = seq.fold(init=[], (acc, x) => {
        acc.push(x)
        acc
      })
      let rev = seq.rev_fold(init=[], (acc, x) => {
        acc.push(x)
        acc
      })
      fwd == arr && rev == arr.rev()
    },
    count=250,
    seed=20260530,
  )
}

///|
test "quickcheck: list_text_loc and Label::text_loc never panic on empty or non-empty Seqs" {
  @quickcheck.check(
    (lines : Array[String]) => {
      let block_lines = @cmark.Seq::from_array(
        lines.map(s => @cmark.BlockLine(@cmark.Node::new(s))),
      )
      ignore(@cmark.BlockLine::list_text_loc(block_lines))
      let tights = @cmark.Seq::from_array(
        lines.map(s => @cmark.Tight::{ blanks: "", node: @cmark.Node::new(s), }),
      )
      ignore(@cmark.Tight::list_text_loc(tights))
      let label = @cmark.Label::new(key=lines.join(""), tights)
      ignore(label.text_loc())
      true
    },
    count=250,
    seed=20260531,
  )
}

///|
test "quickcheck: LinkDefinitionLayout::for_dest handles parens, spaces, angle brackets, and control chars" {
  @quickcheck.check(
    (input : InfoStringInput) => {
      let dest = input.tokens.join("")
      let layout = @cmark.LinkDefinitionLayout::for_dest(dest)
      // Any dest containing ASCII space or control char must use angle brackets.
      let has_space_or_ctrl = dest
        .iter()
        .any(c => c == ' ' || c.to_int() <= 0x1F || c.to_int() == 0x7F)
      if has_space_or_ctrl && !layout.angled_dest {
        return false
      }
      true
    },
    count=250,
    seed=20260532,
  )
}

///|
test "quickcheck: Mapper destructive and expansive transforms never panic" {
  @quickcheck.check(
    (input : AstDoc) => {
      let src = input.tokens.join("")
      let doc = @cmark.Doc::from_string(
        src,
        strict=false,
        locs=true,
        cjk_friendly=true,
        math_delimiters=Both,
      )
      // 1. Delete all blocks
      let del_blocks = @cmark.Mapper::new(block=(_, _) => {
        @cmark.Mapper::delete()
      })
      ignore(del_blocks.map_doc(doc))
      // 2. Delete all inlines
      let del_inlines = @cmark.Mapper::new(inline=(_, _) => {
        @cmark.Mapper::delete()
      })
      ignore(del_inlines.map_doc(doc))
      // 3. Delete only Text nodes
      let del_text = @cmark.Mapper::new(inline=(_, i) => {
        match i {
          Text(_) => @cmark.Mapper::delete()
          _ => Default
        }
      })
      ignore(del_text.map_doc(doc))
      // 4. Expand every Text node into Inlines([Text, Text])
      let expand_text = @cmark.Mapper::new(inline=(_, i) => {
        match i {
          Text({ v, meta, }) =>
            @cmark.Mapper::ret(
              Inlines({
                v: @cmark.Seq::from_array([
                  Text({ v, meta, }),
                  Text({ v: "", meta, }),
                ]),
                meta,
              }),
            )
          _ => Default
        }
      })
      ignore(expand_text.map_doc(doc))
      true
    },
    count=200,
    seed=20260533,
  )
}

///|
test "quickcheck: Doc::from_string with custom LabelResolverFn never panics" {
  @quickcheck.check(
    (input : AstDoc) => {
      let src = input.tokens.join("")
      let drop_all = @cmark.LabelResolverFn(_ => None)
      ignore(@cmark.Doc::from_string(src, strict=false, resolver=drop_all))
      let keep_new = @cmark.LabelResolverFn(ctx => {
        match ctx {
          Def(_, cur) => Some(cur)
          Ref(_, _, def) => def
        }
      })
      ignore(@cmark.Doc::from_string(src, strict=false, resolver=keep_new))
      true
    },
    count=200,
    seed=20260534,
  )
}

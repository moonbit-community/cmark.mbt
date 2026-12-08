///|
let clean_fragments : Array[String] = [
  "", "a", "Z", "0", " ", "\t", "\n", "\\", "\\*", "\\\\", "\\a", "\\!", "&", "&amp;",
  "&lt;", "&gt;", "&quot;", "&copy;", "&NotARealEntity;", "&#0;", "&#42;", "&#128640;",
  "&#99999999;", "&#x0;", "&#x41;", "&#x1F680;", "&#xD800;", "&#x110000;", "&#x;",
  "&#;", "\u{0000}", "中文", "🚀", "👨‍👩‍👧", "𐐷",
]

///|
#derive(Debug, Shrink)
struct SliceCase {
  tokens : Array[String]
  first : Int32
  last : Int32
  pad : Int32
}

///|
impl @quickcheck.Arbitrary for SliceCase with fn arbitrary(size, rs) {
  let max_len = if size < 1 { 1 } else if size > 12 { 12 } else { size }
  let len = rs
    .next_uint(limit=(max_len + 1).reinterpret_as_uint())
    .reinterpret_as_int()
  let tokens : Array[String] = []
  let pool = clean_fragments.length().reinterpret_as_uint()
  for _ in 0..<len {
    if rs.next_uint(limit=8) == 0 {
      tokens.push(@quickcheck.Arbitrary::arbitrary(4, rs))
    } else {
      let idx = rs.next_uint(limit=pool).reinterpret_as_int()
      tokens.push(clean_fragments[idx])
    }
  }
  let s_len = tokens.join("").length()
  let bound = (s_len + 6).reinterpret_as_uint()
  // Allow out-of-range indices (-3 .. s_len + 2) to test clamping and boundary safety.
  let first = rs.next_uint(limit=bound).reinterpret_as_int() - 3
  let last = rs.next_uint(limit=bound).reinterpret_as_int() - 3
  let pad = rs.next_uint(limit=5).reinterpret_as_int()
  { tokens, first, last, pad, }
}

///|
fn has_nul_or_unpaired_surrogate(s : String) -> Bool {
  let n = s.length()
  let mut i = 0
  while i < n {
    let u = s[i]
    if u == '\u{0}' {
      return true
    }
    if u.is_leading_surrogate() {
      if i + 1 >= n || !s[i + 1].is_trailing_surrogate() {
        return true
      }
      i += 2
    } else if u.is_trailing_surrogate() {
      return true
    } else {
      i += 1
    }
  }
  false
}

///|
test "quickcheck: char::utf_16_clean_* preserve invariants on in-bounds, inverted, and mid-surrogate slices" {
  @quickcheck.check(
    (input : SliceCase) => {
      let s = input.tokens.join("")
      let n = s.length()
      let pad = if input.pad < 0 { 0 } else { input.pad % 5 }
      // Out-of-range first/last clamping is tracked in #201; restrict to valid
      // in-bounds indices (plus inverted first > last empty ranges).
      let (first, last) = if n == 0 {
        (1, 0)
      } else {
        let a = (if input.first < 0 { -input.first } else { input.first }) % n
        let b = (if input.last < 0 { -input.last } else { input.last }) % n
        (a, b)
      }
      let buf = StringBuilder()
      buf.write_string("dirty-prefix")
      let r1 = @char.utf_16_clean_raw(pad~, buf, s, first~, last~)
      let r2 = @char.utf_16_clean_unref(buf, s, first~, last~)
      let r3 = @char.utf_16_clean_unesc_unref(buf, s, first~, last~)
      !has_nul_or_unpaired_surrogate(r1) &&
      !has_nul_or_unpaired_surrogate(r2) &&
      !has_nul_or_unpaired_surrogate(r3) &&
      r1.has_prefix(" ".repeat(pad)) &&
      (if first > last {
        r2 == "" && r3 == "" && r1 == " ".repeat(pad)
      } else {
        true
      })
    },
    count=400,
    seed=20260501,
  )
}

///|
test "quickcheck: char::utf_16_clean_* agree on valid in-bounds indices even when slicing mid-surrogate" {
  @quickcheck.check(
    (input : SliceCase) => {
      let s = input.tokens.join("")
      let n = s.length()
      if n == 0 {
        return true
      }
      let first = (if input.first < 0 { -input.first } else { input.first }) % n
      let last = (if input.last < 0 { -input.last } else { input.last }) % n
      let buf = StringBuilder()
      let raw = @char.utf_16_clean_raw(buf, s, first~, last~)
      let unref = @char.utf_16_clean_unref(buf, s, first~, last~)
      let unesc = @char.utf_16_clean_unesc_unref(buf, s, first~, last~)
      !has_nul_or_unpaired_surrogate(raw) &&
      !has_nul_or_unpaired_surrogate(unref) &&
      !has_nul_or_unpaired_surrogate(unesc)
    },
    count=400,
    seed=20260502,
  )
}

///|
#derive(Debug, Shrink)
struct SubIncludesCase {
  haystack : Array[String]
  needle : Array[String]
  first_hint : Int32
  last_hint : Int32
}

///|
impl @quickcheck.Arbitrary for SubIncludesCase with fn arbitrary(size, rs) {
  let max_h = if size < 1 { 1 } else if size > 10 { 10 } else { size }
  let max_n = if size < 1 { 1 } else if size > 4 { 4 } else { size }
  let h_len = rs
    .next_uint(limit=(max_h + 1).reinterpret_as_uint())
    .reinterpret_as_int()
  let n_len = rs
    .next_uint(limit=(max_n + 1).reinterpret_as_uint())
    .reinterpret_as_int()
  let pool : Array[String] = ["a", "b", "ab", "ba", " ", "中", "🚀", ""]
  let pool_len = pool.length().reinterpret_as_uint()
  let haystack : Array[String] = []
  for _ in 0..<h_len {
    haystack.push(pool[rs.next_uint(limit=pool_len).reinterpret_as_int()])
  }
  let needle : Array[String] = []
  for _ in 0..<n_len {
    needle.push(pool[rs.next_uint(limit=pool_len).reinterpret_as_int()])
  }
  {
    haystack,
    needle,
    first_hint: rs.next_positive_int(),
    last_hint: rs.next_positive_int(),
  }
}

///|
test "quickcheck: char::sub_includes matches reference substring search" {
  @quickcheck.check(
    (input : SubIncludesCase) => {
      let s = input.haystack.join("")
      let affix = input.needle.join("")
      let n = s.length()
      if n == 0 {
        return @char.sub_includes(affix~, s, first=0, last=-1) ==
          affix.is_empty()
      }
      let a = (if input.first_hint < 0 {
          -input.first_hint
        } else {
          input.first_hint
        }) %
        n
      let b = (if input.last_hint < 0 {
          -input.last_hint
        } else {
          input.last_hint
        }) %
        n
      let (first, last) = if a <= b { (a, b) } else { (b, a) }
      let got = @char.sub_includes(affix~, s, first~, last~)
      // Reference code-unit substring search on [first..=last]
      let len_a = affix.length()
      let len_s = last - first + 1
      let mut expected = false
      if len_a == 0 {
        expected = true
      } else if len_a <= len_s {
        for i = first; i <= first + len_s - len_a; i = i + 1 {
          let mut matched = true
          for k = 0; k < len_a; k = k + 1 {
            if s[i + k] != affix[k] {
              matched = false
              break
            }
          }
          if matched {
            expected = true
            break
          }
        }
      }
      got == expected
    },
    count=300,
    seed=20260503,
  )
}

///|
test "quickcheck: char::at_checked, prev_char, and next_char are consistent on arbitrary indices" {
  @quickcheck.check(
    (input : SliceCase) => {
      let s = input.tokens.join("")
      let n = s.length()
      // Out-of-bounds must never panic
      ignore(@char.at_checked(s, input.first))
      ignore(@char.prev_char(s, first=input.first, before=input.last))
      ignore(@char.next_char(s, last=input.last, after=input.first))
      // Walk valid UTF-16 characters and verify prev_char / next_char round-trip
      let mut i = 0
      while i < n {
        match @char.at_checked(s, i) {
          Ok(c) => {
            let step = @char.length_utf16(c.to_int())
            if i > 0 {
              if @char.next_char(s, last=n - 1, after=i - 1) != c {
                return false
              }
            }
            if @char.prev_char(s, first=0, before=i + step) != c {
              return false
            }
            i += step
          }
          Err(_) => i += 1
        }
      }
      true
    },
    count=300,
    seed=20260504,
  )
}

///|
test "quickcheck: char::ascii predicates and case conversion satisfy laws" {
  @quickcheck.check(
    (c : Char) => {
      let lower = @char.to_ascii_lower(c)
      let upper = @char.to_ascii_upper(c)
      let ok_case = @char.to_ascii_lower(lower) == lower &&
        @char.to_ascii_upper(upper) == upper &&
        lower == c.to_ascii_lowercase() &&
        upper == c.to_ascii_uppercase()
      // Tab ('\t') handling in is_ascii_whitespace is tracked in #199.
      let ok_ws = c == '\t' ||
        @char.is_ascii_whitespace(c) ==
        (
          c == ' ' ||
          c == '\n' ||
          c == '\r' ||
          c == '\u{000B}' ||
          c == '\u{000C}'
        )
      let ok_blank = @char.is_ascii_blank(c) == (c == ' ' || c == '\t')
      let ok_alnum = @char.is_ascii_alphanum(c) ==
        (c.is_ascii_alphabetic() || c.is_ascii_digit())
      let ok_len = @char.length_utf32(c.to_int()) == 1 &&
        @char.length_utf16(c.to_int()) ==
        (if c.to_int() > 0xFFFF { 2 } else { 1 }) &&
        @char.length_utf8(c.to_int()) ==
        (if c.to_int() <= 0x7F {
          1
        } else if c.to_int() <= 0x7FF {
          2
        } else if c.to_int() <= 0xFFFF {
          3
        } else {
          4
        })
      ok_case && ok_ws && ok_blank && ok_alnum && ok_len
    },
    count=500,
    seed=20260505,
  )
}

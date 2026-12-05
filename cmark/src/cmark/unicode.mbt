// Unicode character classification with platform-specific implementations
//
// Whitespace and punctuation use the JS engine's Unicode data on that backend.
// CJK classification uses the dependency's width and emoji tables on every
// backend, so its character ranges follow the same Unicode version.
//
// IMPLEMENTATION DIFFERENCES:
//
// 1. is_whitespace:
//    - JS backend: Uses \s regex, including non-ASCII spaces and U+FEFF,
//      but excluding U+0085.
//    - Non-JS backend: Uses the Unicode White_Space property (~25 characters)
//      including U+2028 (Line Separator), U+2029 (Paragraph Separator), etc.
//
// 2. is_punctuation:
//    - JS backend: Uses \p{P} regex, depends on JS engine's Unicode version
//    - Non-JS backend: Uses the `moonbit-community/unicode` tables, i.e. one
//      fixed Unicode version (18.0.0)
//    - Both cover Unicode punctuation categories (Pc, Pd, Pe, Pf, Pi, Po, Ps)
//    - May differ for newly added punctuation in newer Unicode versions
//
// 3. is_unicode_punctuation (private): punctuation (P) or symbol (S)
//    categories, the CommonMark definition of punctuation for emphasis.
//    Same differences as is_punctuation.
//
// For CommonMark parsing, these differences have minimal impact since
// Markdown primarily uses ASCII whitespace and punctuation characters.

// JS backend implementation using JS FFI

///|
/// Check if a character is a Unicode whitespace
/// Uses JS regex \s for whitespace detection
/// JS \s differs from Unicode White_Space on U+0085 and U+FEFF.
#cfg(target="js")
pub fn is_whitespace(c : Char) -> Bool {
  is_whitespace_ffi(c.to_int())
}

///|
/// Check if a character is a Unicode punctuation
/// Uses JS Unicode property escapes for punctuation detection
#cfg(target="js")
pub fn is_punctuation(c : Char) -> Bool {
  is_punctuation_ffi(c.to_int())
}

///|
/// Check if a character is a
/// [Unicode punctuation character](https://spec.commonmark.org/0.31.2/#unicode-punctuation-character),
/// i.e. in the Unicode `P` (punctuation) or `S` (symbol) general categories.
#cfg(target="js")
fn is_unicode_punctuation(c : Char) -> Bool {
  is_unicode_punctuation_ffi(c.to_int())
}

///|
#cfg(target="js")
extern "js" fn is_unicode_punctuation_ffi(code : Int32) -> Bool =
  #|(code) => /[\p{P}\p{S}]/u.test(String.fromCodePoint(code))

///|
#cfg(target="js")
extern "js" fn is_whitespace_ffi(code : Int32) -> Bool =
  #|(code) => {
  #|  const char = String.fromCodePoint(code);
  #|  // Match Unicode whitespace using JS regex
  #|  return /\s/.test(char);
  #|}

///|
#cfg(target="js")
extern "js" fn is_punctuation_ffi(code : Int32) -> Bool =
  #|(code) => {
  #|  const char = String.fromCodePoint(code);
  #|  // Match Unicode punctuation categories (Pc, Pd, Pe, Pf, Pi, Po, Ps)
  #|  return /[\p{P}]/u.test(char);
  #|}

// Non-JS backend implementation using the `moonbit-community/unicode` tables.

///|
// These values are intentionally unused by the JS implementation; they keep
// the `@unicode` import live on every target.
let _unicode_is_whitespace : (Char) -> Bool = @unicode.is_white_space

///|
// `true` for the Unicode `P` (punctuation) general category group.
let _unicode_is_punctuation : (Char) -> Bool = @unicode.is_punctuation

///|
// `true` for the Unicode `P` (punctuation) or `S` (symbol) general category
// groups, with a single category lookup. `@unicode.is_punctuation` covers `P`
// only, while CommonMark counts both groups as punctuation.
let _unicode_is_unicode_punctuation : (Char) -> Bool = c => {
  let group = @unicode.general_category(c).group()
  group is P || group is S
}

///|
/// Check if a character is a Unicode whitespace
/// Uses the Unicode White_Space property
#cfg(not(target="js"))
pub fn is_whitespace(c : Char) -> Bool {
  _unicode_is_whitespace(c)
}

///|
/// Check if a character is a Unicode punctuation
/// Uses the Unicode `P` (punctuation) general category group
#cfg(not(target="js"))
pub fn is_punctuation(c : Char) -> Bool {
  _unicode_is_punctuation(c)
}

///|
/// Check if a character is a
/// [Unicode punctuation character](https://spec.commonmark.org/0.31.2/#unicode-punctuation-character),
/// i.e. in the Unicode `P` (punctuation) or `S` (symbol) general categories.
#cfg(not(target="js"))
fn is_unicode_punctuation(c : Char) -> Bool {
  _unicode_is_unicode_punctuation(c)
}

///|
fn is_space_separator(c : Char) -> Bool {
  match c {
    ' '
    | '\u{A0}'
    | '\u{1680}'
    | '\u{2000}'..<='\u{200A}'
    | '\u{202F}'
    | '\u{205F}'
    | '\u{3000}' => true
    _ => false
  }
}

///|
// CommonMark whitespace is Zs plus TAB, LF, FF and CR; VT is excluded.
fn is_commonmark_whitespace(c : Char) -> Bool {
  c is ('\t' | '\n' | '\u{C}' | '\r') || is_space_separator(c)
}

///|
// Temporary CJK emphasis compatibility: these Unicode 18 Hangul Jamo ranges
// supplement the width check while @unicode lacks the Script property API.
// Once we upgrade to a release with that API, remove this helper and have
// callers combine the upstream properties directly.
// https://github.com/moonbit-community/tonyfettes-unicode/issues/109
fn is_cjk_character(c : Char) -> Bool {
  match c {
    '\u{1160}'..<='\u{11FF}'
    | '\u{D7B0}'..<='\u{D7C6}'
    | '\u{D7CB}'..<='\u{D7FB}' => true
    _ =>
      @unicode.east_asian_width(c) is (W | F | H) &&
      !@unicode.is_emoji_presentation(c)
  }
}

///|
test "rev_drop_spaces when start is less than first" {
  debug_inspect(
    @cmark_base.rev_drop_spaces("hello world", first=5, start=3),
    content="4",
  )
}

///|
test "rev_drop_spaces with spaces" {
  debug_inspect(
    @cmark_base.rev_drop_spaces("hello   world", first=0, start=7),
    content="4",
  )
}

///|
test "rev_drop_spaces with no spaces" {
  debug_inspect(
    @cmark_base.rev_drop_spaces("hello", first=0, start=4),
    content="4",
  )
}

///|
test "first_non_escaped_char tracks backslash parity (#204)" {
  debug_inspect(
    @cmark_base.first_non_escaped_char('|', "a\\|b", last=3, start=0),
    content="4",
  )
  debug_inspect(
    @cmark_base.first_non_escaped_char('|', "a\\\\|b", last=4, start=0),
    content="3",
  )
  debug_inspect(
    @cmark_base.first_non_escaped_char('|', "a\\\\\\|b", last=5, start=0),
    content="6",
  )
  debug_inspect(
    @cmark_base.first_non_escaped_char(']', "^a\\\\]:", last=5, start=0),
    content="4",
  )
}

/// U+2060 WORD JOINER: no line break here, and nothing drawn.
const wordJoiner = '⁠';

final _withinWord = RegExp('(?<=[가-힣])(?=[가-힣])');

/// [text] with the Hangul letters of each word joined, so a line breaks only
/// between words, as Korean is set (CSS word-break: keep-all). Flutter would
/// otherwise break a Korean word anywhere ("좋" / "아요"). Other text is
/// left as it is.
String keepWords(String text) => text.replaceAll(_withinWord, wordJoiner);

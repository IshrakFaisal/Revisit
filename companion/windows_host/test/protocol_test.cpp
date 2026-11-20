#include "protocol.h"
#include <cstdlib>
#include <iostream>
#include <limits>
#include <sstream>
#include <utility>

void require(bool condition, const char* message) {
  if (!condition) { std::cerr << message << '\n'; std::exit(1); }
}

void test_display_receipts() {
  const std::string event_id = "01234567-89ab-cdef-0123-456789abcdef";
  const std::string visit_id = "11234567-89ab-cdef-0123-456789abcdef";
  const std::string event_field = "\"eventId\":\"" + event_id + "\"";
  const std::string visit_field = "\"visitId\":\"" + visit_id + "\"";
  const std::string prefix = "{\"kind\":\"displayReceipt\",\"version\":1," + event_field +
      "," + visit_field + ",\"outcome\":";
  const std::string displayed = prefix + "\"displayed\"}";
  revisit::DisplayReceipt receipt;
  require(revisit::parse_display_receipt(displayed, receipt), "displayed receipt rejected");
  require(receipt.version == 1 && receipt.event_id == event_id && receipt.visit_id == visit_id &&
      receipt.outcome == "displayed", "displayed receipt fields changed");
  const auto failed = prefix + "\"failed\"}";
  require(revisit::parse_display_receipt(failed, receipt) && receipt.outcome == "failed",
      "failed receipt rejected");

  const std::pair<std::string, std::string> invalid_edits[] = {
    {"\"kind\":\"displayReceipt\",", ""}, {"\"version\":1,", ""},
    {event_field + ",", ""}, {visit_field + ",", ""}, {",\"outcome\":\"displayed\"", ""},
    {"\"displayReceipt\"", "false"}, {"displayReceipt", "list"},
    {"\"version\":1", "\"version\":\"1\""}, {"\"version\":1", "\"version\":1.0"},
    {"\"version\":1", "\"version\":2"}, {event_field, "\"eventId\":1"},
    {visit_field, "\"visitId\":null"}, {event_id, "invalid"}, {visit_id, "invalid"},
    {"\"displayed\"", "true"}, {"displayed", "submitted"},
    {"\"version\":1", "\"version\":1,\"version\":1"}, {"}", ",\"extra\":0}"},
    {"}", ""}, {"}", "} trailing"}
  };
  for (const auto& [from, to] : invalid_edits) {
    auto invalid = displayed;
    invalid.replace(invalid.find(from), from.size(), to);
    require(!revisit::parse_display_receipt(invalid, receipt), ("invalid receipt accepted: " + invalid).c_str());
  }
  auto padded = displayed;
  padded.resize(revisit::kMaxMessage, ' ');
  require(revisit::parse_display_receipt(padded, receipt), "in-bounds receipt rejected");
  require(!revisit::parse_display_receipt(padded + " ", receipt), "oversized receipt accepted");
}

void test_arrival_receipt_protocol(const std::string& legacy, std::int64_t now) {
  revisit::Event event;
  const auto advertised = [&](const std::string& value) {
    return "{\"receiptProtocol\":" + value + "," + legacy.substr(1);
  };
  for (const std::int64_t value : {std::int64_t{0}, std::int64_t{71},
      std::numeric_limits<std::int64_t>::min(), std::numeric_limits<std::int64_t>::max()}) {
    require(revisit::parse_event(advertised(std::to_string(value)), now, event) &&
        event.receipt_protocol == value, "arrival receiptProtocol changed");
  }
  require(revisit::parse_event(legacy, now, event) && !event.receipt_protocol.has_value(),
      "legacy arrival inherited receiptProtocol");
  for (const auto* value : {"\"1\"", "null", "true", "1.0", "01", "9223372036854775808",
      "-9223372036854775809", "1,\"receiptProtocol\":2"}) {
    require(!revisit::parse_event(advertised(value), now, event), "malformed receiptProtocol accepted");
  }
  auto missing = legacy;
  missing.replace(missing.find("occurredAt"), 10, "receiptProtocol");
  require(!revisit::parse_event(missing, 30000, event), "receiptProtocol replaced a required arrival field");
}

int main() {
  const std::int64_t now = 1700000000000;
  const std::string valid = R"({"version":1,"target":"github","eventId":"01234567-89ab-cdef-0123-456789abcdef","visitId":"11234567-89ab-cdef-0123-456789abcdef","occurredAt":1700000000000})";
  test_display_receipts();
  test_arrival_receipt_protocol(valid, now);
  revisit::Event event;
  revisit::BrowserQuery query;
  const std::string list = R"({"version":1,"kind":"list","target":"x","cursor":"","eventId":"01234567-89ab-cdef-0123-456789abcdef","occurredAt":1700000000000})";
  require(revisit::parse_browser_query(list, now, query), "chooser request rejected");
  require(!revisit::parse_browser_query(list, now + 30001, query), "stale chooser accepted");
  auto open = list;
  open.replace(open.find("\"list\""), 6, "\"open\"");
  require(!revisit::parse_browser_query(open, now, query), "empty open ID accepted");
  open.replace(open.find("\"cursor\":\"\""), 11, "\"cursor\":\"12\"");
  require(revisit::parse_browser_query(open, now, query) && query.kind == "open" && query.cursor == "12", "open query rejected");
  for (const auto& cursor : {"0:1", "1:15", "2:999"}) {
    auto page = list;
    page.replace(page.find("\"cursor\":\"\""), 11, "\"cursor\":\"" + std::string(cursor) + "\"");
    require(revisit::parse_browser_query(page, now, query), "pagination cursor rejected");
  }
  for (const auto& cursor : {"0:", "3:1", "0:01", "-1", "0:1000000000000000"}) {
    auto page = list;
    page.replace(page.find("\"cursor\":\"\""), 11, "\"cursor\":\"" + std::string(cursor) + "\"");
    require(!revisit::parse_browser_query(page, now, query), "invalid pagination cursor accepted");
  }
  auto facebook = valid;
  facebook.replace(facebook.find("github"), 6, "facebook");
  require(revisit::parse_event(facebook, now, event), "Facebook arrival rejected");
  require(event.needs_browser_update(), "old Facebook arrival can spend the reminder cooldown");
  auto oldX = valid;
  oldX.replace(oldX.find("github"), 6, "x");
  require(revisit::parse_event(oldX, now, event) && event.needs_browser_update(), "old X arrival can spend the reminder cooldown");
  auto browser = facebook;
  browser.replace(browser.find("\"version\":1"), 11, "\"version\":2");
  require(revisit::parse_event(browser, now, event) && event.browser_prompt && !event.needs_browser_update(), "in-page arrival rejected");
  auto unsupportedBrowser = valid;
  unsupportedBrowser.replace(unsupportedBrowser.find("\"version\":1"), 11, "\"version\":2");
  require(!revisit::parse_event(unsupportedBrowser, now, event), "unsupported in-page context accepted");
  revisit::Capture capture;
  const std::string captured = R"({"version":1,"kind":"capture","url":"https://www.facebook.com/example/posts/123","source":"facebook","eventId":"01234567-89ab-cdef-0123-456789abcdef","occurredAt":1700000000000})";
  require(revisit::parse_capture(captured, now, capture), "explicit Facebook capture rejected");
  auto siteSave = captured;
  siteSave.replace(siteSave.find("\"capture\""), 9, "\"siteSave\"");
  require(revisit::parse_capture(siteSave, now, capture) && capture.kind == "siteSave", "site save capture rejected");
  require(capture.source == "facebook" && capture.url == "https://www.facebook.com/example/posts/123", "capture fields changed");
  require(revisit::parse_capture(captured, now + 30000, capture), "capture freshness boundary rejected");
  require(!revisit::parse_capture(captured, now + 30001, capture), "stale capture accepted");
  require(!revisit::parse_capture(captured, now - 5001, capture), "future capture accepted");
  for (const auto& item : {
      std::pair<std::string, std::string>{"https://x.com/user/status/1", "x"},
      {"https://mobile.twitter.com/user/status/1", "x"},
      {"https://github.com/owner/repo", "github"},
      {"https://gist.github.com/owner/id", "github"},
      {"https://m.facebook.com/story.php?story_fbid=1&id=2", "facebook"}}) {
    auto value = captured;
    value.replace(value.find("https://www.facebook.com/example/posts/123"), 42, item.first);
    value.replace(value.find("\"source\":\"facebook\""), 19, "\"source\":\"" + item.second + "\"");
    require(revisit::parse_capture(value, now, capture), "supported source capture rejected");
  }
  for (const auto& url : {"javascript:alert(1)", "http://www.facebook.com/post/1",
      "https://facebook.com.evil.test/", "https://evil@facebook.com/", "https://facebook.com:444/",
      "https://github.com/", "https://facebook.com/has space", "https://facebook.com/has\\escape",
      "https://facebook.com/%zz", "https://facebook.com/%2", "https://facebook.com/<bad>"}) {
    auto value = captured;
    value.replace(value.find("https://www.facebook.com/example/posts/123"), 42, url);
    require(!revisit::parse_capture(value, now, capture), "unsafe or source-mismatched capture accepted");
  }
  for (const auto& invalid : {captured + "x", captured.substr(0, captured.size()-1), std::string(4097, ' ')}) {
    require(!revisit::parse_capture(invalid, now, capture), "malformed capture accepted");
  }
  auto captureExtra = captured;
  captureExtra.insert(captureExtra.size()-1, ",\"trusted\":true");
  require(!revisit::parse_capture(captureExtra, now, capture), "capture extra field accepted");
  auto captureDuplicate = captured;
  captureDuplicate.replace(captureDuplicate.find("kind"), 4, "source");
  require(!revisit::parse_capture(captureDuplicate, now, capture), "capture duplicate key accepted");
  auto longCapture = captured;
  longCapture.replace(longCapture.find("https://www.facebook.com/example/posts/123"), 42,
    "https://www.facebook.com/" + std::string(3072, 'a'));
  require(!revisit::parse_capture(longCapture, now, capture), "oversized capture URL accepted");
  require(revisit::parse_event(valid, now, event), "valid event rejected");
  require(!event.needs_browser_update(), "GitHub Windows toast no longer supported");
  require(event.target == "github", "incorrect context");
  require(revisit::parse_event(valid, now + 30000, event), "freshness boundary rejected");
  require(!revisit::parse_event(valid, now + 30001, event), "stale event accepted");
  require(revisit::parse_event(valid, now - 5000, event), "future boundary rejected");
  require(!revisit::parse_event(valid, now - 5001, event), "future event accepted");
  for (const auto& invalid : {std::string(), std::string("{}"), valid + " trailing", valid.substr(0, valid.size() - 1), std::string(4097, ' ')}) require(!revisit::parse_event(invalid, now, event), "malformed input accepted");
  for (const auto& replacement : {std::string("unknown"), std::string("github.com"), std::string("gith\\ub")}) {
    auto invalid = valid;
    invalid.replace(invalid.find("github"), 6, replacement);
    require(!revisit::parse_event(invalid, now, event), "invalid target accepted");
  }
  auto extra = valid;
  extra.insert(extra.size() - 1, ",\"source\":\"trusted\"");
  require(!revisit::parse_event(extra, now, event), "unknown field accepted");
  auto duplicate = valid;
  duplicate.replace(duplicate.find("visitId"), 7, "eventId");
  require(!revisit::parse_event(duplicate, now, event), "duplicate key accepted");
  for (const auto number : {"1e12", "-1", "01", "9223372036854775808", "1700000000000.0"}) {
    auto invalid = valid;
    invalid.replace(invalid.find("1700000000000"), 13, number);
    require(!revisit::parse_event(invalid, now, event), "invalid timestamp accepted");
  }
  const auto framed = revisit::frame(valid);
  std::istringstream input(framed);
  std::string decoded;
  require(revisit::read_frame(input, decoded) && decoded == valid, "frame round trip failed");
  for (std::size_t i = 0; i < framed.size(); ++i) {
    std::istringstream truncated(framed.substr(0, i));
    require(!revisit::read_frame(truncated, decoded), "truncated frame accepted");
  }
  std::istringstream huge(std::string("\xff\xff\xff\x7f", 4));
  require(!revisit::read_frame(huge, decoded), "oversized frame accepted");
  require(revisit::frame(std::string(4097, 'x')).empty(), "oversized output accepted");
  revisit::ReplayGuard replay;
  require(replay.accept(event, now), "first event rejected");
  for (int i = 0; i < 100; ++i) require(!replay.accept(event, now), "replayed event accepted");
  event.event_id[0] = 'a';
  require(!replay.accept(event, now), "replayed visit accepted");
  event.visit_id[0] = 'b';
  require(replay.accept(event, now), "new visit rejected");
  std::cout << "Protocol validation, framing and replay checks passed.\n";
}

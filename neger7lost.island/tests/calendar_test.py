#!/usr/bin/env python3
"""Tests for bin/island-calendar's ICS parsing and recurrence (no network)."""
import datetime as dt
import importlib.machinery
import importlib.util
import os
import sys
from zoneinfo import ZoneInfo

HERE = os.path.dirname(os.path.abspath(__file__))
loader = importlib.machinery.SourceFileLoader("cal", os.path.join(HERE, "..", "bin", "island-calendar"))
spec = importlib.util.spec_from_loader("cal", loader)
cal = importlib.util.module_from_spec(spec)
loader.exec_module(cal)

ICS = r"""BEGIN:VCALENDAR
VERSION:2.0
BEGIN:VTIMEZONE
TZID:Custom Zone
BEGIN:STANDARD
TZOFFSETTO:+0300
END:STANDARD
END:VTIMEZONE
BEGIN:VEVENT
UID:once
SUMMARY:Dentist
DTSTART:20261210T090000Z
DTEND:20261210T100000Z
LOCATION:Main st\, 4
END:VEVENT
BEGIN:VEVENT
UID:allday
SUMMARY:Holiday
DTSTART;VALUE=DATE:20261212
DTEND;VALUE=DATE:20261213
END:VEVENT
BEGIN:VEVENT
UID:standup
SUMMARY:Standup
DTSTART;TZID=Africa/Casablanca:20261201T093000
DTEND;TZID=Africa/Casablanca:20261201T094500
RRULE:FREQ=WEEKLY;BYDAY=MO,WE,FR;UNTIL=20261231T235959Z
EXDATE;TZID=Africa/Casablanca:20261209T093000
DESCRIPTION:Join https://meet.google.com/abc-defg-hij now
END:VEVENT
BEGIN:VEVENT
UID:standup
RECURRENCE-ID;TZID=Africa/Casablanca:20261211T093000
SUMMARY:Standup (moved)
DTSTART;TZID=Africa/Casablanca:20261211T110000
DTEND;TZID=Africa/Casablanca:20261211T111500
END:VEVENT
BEGIN:VEVENT
UID:review
SUMMARY:Review
DTSTART;TZID=Romance Standard Time:20261208T140000
DURATION:PT1H
RRULE:FREQ=MONTHLY;BYDAY=2TU;COUNT=3
X-MICROSOFT-SKYPETEAMSMEETINGURL:https://teams.microsoft.com/l/meetup-join/19%3ameeting_x
END:VEVENT
BEGIN:VEVENT
UID:custom
SUMMARY:Custom zone
DTSTART;TZID=Custom Zone:20261215T100000
DTEND;TZID=Custom Zone:20261215T110000
END:VEVENT
BEGIN:VEVENT
UID:gone
SUMMARY:Cancelled thing
STATUS:CANCELLED
DTSTART:20261211T120000Z
DTEND:20261211T130000Z
END:VEVENT
END:VCALENDAR
"""

local = ZoneInfo("Africa/Casablanca")
start = dt.datetime(2026, 12, 1, tzinfo=local)
end = dt.datetime(2027, 3, 1, tzinfo=local)
evs = cal.events_for(ICS, {"name": "Test", "color": "#ffffff"}, start, end, local)


def find(title):
    return [e for e in evs if e["title"] == title]


def at(ms, tz=local):
    return dt.datetime.fromtimestamp(ms / 1000, tz)


n = 0
def check(cond, msg):
    global n
    if not cond:
        print("FAIL -", msg)
        for e in evs:
            print("   ", e["title"], at(e["start"]))
        sys.exit(1)
    n += 1

d = find("Dentist")
check(len(d) == 1 and at(d[0]["start"], dt.timezone.utc).hour == 9, "single UTC event")
check(d[0]["location"] == "Main st, 4", "escaped comma in LOCATION")
h = find("Holiday")
check(len(h) == 1 and h[0]["allDay"], "all-day event")

s = find("Standup")
days = sorted(at(e["start"]).day for e in s)
check(9 not in days, "EXDATE removed 9 Dec")
check(11 not in days, "moved occurrence leaves its slot")
check(days[:4] == [2, 4, 7, 14], f"weekly MO/WE/FR from 1 Dec: {days[:6]}")
check(all(at(e["start"]).month == 12 for e in s), "UNTIL stops at year end")
check(s[0]["link"] == "https://meet.google.com/abc-defg-hij", "Meet link found")
m = find("Standup (moved)")
check(len(m) == 1 and at(m[0]["start"]).hour == 11, "RECURRENCE-ID override at its new time")

r = find("Review")
check(len(r) == 3, f"COUNT=3 monthly: {len(r)}")
check([at(e["start"], ZoneInfo("Europe/Paris")).day for e in r] == [8, 12, 9], "2nd Tuesday: 8 Dec, 12 Jan, 9 Feb")
check(at(r[0]["start"], ZoneInfo("Europe/Paris")).hour == 14, "Windows zone name mapped")
check(r[0]["end"] - r[0]["start"] == 3600000, "DURATION")
check(r[0]["link"].startswith("https://teams.microsoft.com/"), "Teams link found")

c = find("Custom zone")
check(len(c) == 1 and at(c[0]["start"], dt.timezone.utc).hour == 7, "VTIMEZONE offset fallback")
check(not find("Cancelled thing"), "cancelled events dropped")

# A weekday series that started years ago still shows up, quickly.
import time as _t
old = "BEGIN:VCALENDAR\nBEGIN:VEVENT\nUID:old\nSUMMARY:Old daily\nDTSTART:20120102T090000Z\nDTEND:20120102T091500Z\nRRULE:FREQ=DAILY;BYDAY=MO,TU,WE,TH,FR\nEND:VEVENT\nEND:VCALENDAR\n"
t0 = _t.time()
oe = cal.events_for(old, {"name": "T", "color": "#ffffff"}, start, end, local)
check(len(oe) > 40, f"old weekday series reaches the window ({len(oe)})")
check(_t.time() - t0 < 0.5, "and quickly")
check(not cal.LINK.search("https://secure-zoom.us/j/1"), "look-alike meeting domains refused")


# ---------------------------------------------------------------- time zones

UTC = dt.timezone.utc
TZ_ICS = r"""BEGIN:VCALENDAR
BEGIN:VTIMEZONE
TZID:Customized Time Zone
BEGIN:STANDARD
DTSTART:16010101T030000
TZOFFSETFROM:+0200
TZOFFSETTO:+0100
RRULE:FREQ=YEARLY;INTERVAL=1;BYDAY=-1SU;BYMONTH=10
END:STANDARD
BEGIN:DAYLIGHT
DTSTART:16010101T020000
TZOFFSETFROM:+0100
TZOFFSETTO:+0200
RRULE:FREQ=YEARLY;INTERVAL=1;BYDAY=-1SU;BYMONTH=3
END:DAYLIGHT
END:VTIMEZONE
BEGIN:VEVENT
UID:q
SUMMARY:Quoted
DTSTART;TZID="(UTC+01:00) Amsterdam, Berlin, Bern, Rome, Stockholm, Vienna":20261216T120000
DTEND;TZID="(UTC+01:00) Amsterdam, Berlin, Bern, Rome, Stockholm, Vienna":20261216T130000
END:VEVENT
BEGIN:VEVENT
UID:w
SUMMARY:Custom winter
DTSTART;TZID=Customized Time Zone:20261216T090000
DTEND;TZID=Customized Time Zone:20261216T093000
END:VEVENT
BEGIN:VEVENT
UID:s
SUMMARY:Custom summer
DTSTART;TZID=Customized Time Zone:20270701T090000
DTEND;TZID=Customized Time Zone:20270701T093000
END:VEVENT
BEGIN:VEVENT
UID:p
SUMMARY:Paris label summer
DTSTART;TZID="(UTC+01:00) Brussels, Copenhagen, Madrid, Paris":20270701T090000
DTEND;TZID="(UTC+01:00) Brussels, Copenhagen, Madrid, Paris":20270701T100000
END:VEVENT
BEGIN:VEVENT
UID:ad
SUMMARY:Outlook all day
DTSTART;TZID=Romance Standard Time:20261217T000000
DTEND;TZID=Romance Standard Time:20261218T000000
X-MICROSOFT-CDO-ALLDAYEVENT:TRUE
END:VEVENT
END:VCALENDAR
"""
evs = cal.events_for(TZ_ICS, {"name": "T", "color": "#ffffff"}, start, dt.datetime(2027, 8, 1, tzinfo=local), local)
q = find("Quoted")
check(len(q) == 1 and at(q[0]["start"], UTC).hour == 11, "quoted TZID with ':' keeps the event (Berlin, 12:00 = 11:00 UTC)")
w, su = find("Custom winter"), find("Custom summer")
check(len(w) == 1 and at(w[0]["start"], UTC).hour == 8, "custom VTIMEZONE in winter is +01:00")
check(len(su) == 1 and at(su[0]["start"], UTC).hour == 7, "custom VTIMEZONE in summer uses DAYLIGHT +02:00")
pl = find("Paris label summer")
check(len(pl) == 1 and at(pl[0]["start"], UTC).hour == 7, "Outlook '(UTC+01:00) Brussels, …' label is Paris time")
ad = find("Outlook all day")
check(len(ad) == 1 and ad[0]["allDay"] and at(ad[0]["start"]).day == 17 and at(ad[0]["start"]).hour == 0
      and ad[0]["end"] - ad[0]["start"] == 86400000, "X-MICROSOFT-CDO-ALLDAYEVENT with a TZID is all-day on its date")
for label, zone in [("(UTC) Coordinated Universal Time", "UTC"), ("(UTC+00:00) Casablanca", "Africa/Casablanca"),
                    ("(UTC-05:00) Eastern Time (US & Canada)", "America/New_York"),
                    ("(UTC+01:00) Amsterdam, Berlin, Bern, Rome, Stockholm, Vienna", "Europe/Berlin")]:
    z = cal.zone_for(label, {}, local)
    check(getattr(z, "key", None) == zone, f"label {label!r} -> {zone} ({z})")
check(cal.zone_for("(UTC+03:30) Somewhere", {}, local).utcoffset(None) == dt.timedelta(hours=3, minutes=30),
      "unknown label falls back to its fixed offset")
check(cal.zone_for("/mozilla.org/20070129_1/Europe/London", {}, local).key == "Europe/London", "Mozilla-prefixed TZID")
check(cal.parse_line('DTSTART;TZID="a:b;c";VALUE=DATE-TIME:20261216T120000') ==
      ("DTSTART", {"TZID": "a:b;c", "VALUE": "DATE-TIME"}, "20261216T120000"), "parse_line splits outside quotes")
t0 = _t.time()
for _ in range(20000):
    cal.zone_for("Romance Standard Time", {}, local)
    cal.zone_for("Customized Time Zone", {}, local)
check(_t.time() - t0 < 0.5, f"zone lookups are memoized ({_t.time() - t0:.2f}s for 40k)")

# ---------------------------------------------------------------- RRULE (RFC 5545)

def occ(dtstart, rule, until=dt.datetime(2030, 1, 1, tzinfo=UTC), window=None, n=None):
    s = dt.datetime.strptime(dtstart, "%Y%m%dT%H%M").replace(tzinfo=UTC)
    got = cal.occurrences(s, rule, until, max_count=100000, window_start=window)
    return [d.strftime("%Y-%m-%d") for d in got][:n]

def same(got, want, msg):
    check(got == want, f"{msg}: got {got}, want {want}")

same(occ("20261206T0900", "FREQ=WEEKLY;INTERVAL=2;BYDAY=SU,MO;WKST=SU", n=6),
     ["2026-12-06", "2026-12-07", "2026-12-20", "2026-12-21", "2027-01-03", "2027-01-04"], "biweekly SU,MO with WKST=SU")
same(occ("20261206T0900", "FREQ=WEEKLY;INTERVAL=2;BYDAY=SU,MO", n=5),
     ["2026-12-06", "2026-12-14", "2026-12-20", "2026-12-28", "2027-01-03"], "biweekly SU,MO with WKST=MO")
same(occ("20261130T1600", "FREQ=MONTHLY;BYDAY=MO,TU,WE,TH,FR;BYSETPOS=-1", n=5),
     ["2026-11-30", "2026-12-31", "2027-01-29", "2027-02-26", "2027-03-31"], "last weekday of the month (BYSETPOS=-1)")
same(occ("20261208T1500", "FREQ=MONTHLY;INTERVAL=1;BYDAY=TU;BYSETPOS=2;WKST=SU", n=4),
     ["2026-12-08", "2027-01-12", "2027-02-09", "2027-03-09"], "second Tuesday (BYDAY=TU;BYSETPOS=2)")
same(occ("20261204T1000", "FREQ=MONTHLY;BYDAY=FR;COUNT=6"),
     ["2026-12-04", "2026-12-11", "2026-12-18", "2026-12-25", "2027-01-01", "2027-01-08"], "MONTHLY BYDAY without ordinal")
same(occ("20261225T1000", "FREQ=MONTHLY;BYDAY=-1FR", n=3), ["2026-12-25", "2027-01-29", "2027-02-26"], "MONTHLY last Friday")
same(occ("20270131T1000", "FREQ=MONTHLY;BYMONTHDAY=-1", n=4),
     ["2027-01-31", "2027-02-28", "2027-03-31", "2027-04-30"], "MONTHLY BYMONTHDAY=-1")
same(occ("20261231T1000", "FREQ=MONTHLY;COUNT=3"), ["2026-12-31", "2027-01-31", "2027-03-31"], "MONTHLY on the 31st skips short months")
same(occ("20260213T1000", "FREQ=MONTHLY;BYDAY=FR;BYMONTHDAY=13", n=4),
     ["2026-02-13", "2026-03-13", "2026-11-13", "2027-08-13"], "Friday the 13th (BYDAY + BYMONTHDAY)")
same(occ("20260119T0000", "FREQ=YEARLY;BYMONTH=1;BYDAY=3MO", n=3),
     ["2026-01-19", "2027-01-18", "2028-01-17"], "YEARLY 3rd Monday of January")
same(occ("20261126T1200", "FREQ=YEARLY;BYMONTH=11;BYDAY=4TH", n=3),
     ["2026-11-26", "2027-11-25", "2028-11-23"], "YEARLY 4th Thursday of November")
same(occ("20260101T0900", "FREQ=YEARLY;BYMONTH=1,7;BYMONTHDAY=1", n=4),
     ["2026-01-01", "2026-07-01", "2027-01-01", "2027-07-01"], "YEARLY BYMONTH + BYMONTHDAY")
same(occ("20260518T0900", "FREQ=YEARLY;BYDAY=20MO", n=2), ["2026-05-18", "2027-05-17"], "YEARLY 20th Monday of the year")
same(occ("20240229T0900", "FREQ=YEARLY", n=2), ["2024-02-29", "2028-02-29"], "YEARLY on 29 February")
same(occ("20261201T0900", "FREQ=DAILY;INTERVAL=3;COUNT=4"),
     ["2026-12-01", "2026-12-04", "2026-12-07", "2026-12-10"], "DAILY INTERVAL + COUNT")
same(occ("20261201T0900", "FREQ=WEEKLY;BYDAY=TU,TH;UNTIL=20261210"),
     ["2026-12-01", "2026-12-03", "2026-12-08", "2026-12-10"], "WEEKLY with a DATE UNTIL (inclusive)")
same(occ("20261201T0900", "FREQ=WEEKLY;BYDAY=TU,TH;UNTIL=20261210T085959Z"),
     ["2026-12-01", "2026-12-03", "2026-12-08"], "UNTIL before the last slot's time")
same(occ("20261101T0900", "FREQ=DAILY;BYMONTH=12;COUNT=3"), ["2026-12-01", "2026-12-02", "2026-12-03"], "DAILY BYMONTH filter")

# COUNT with an old start: counted arithmetically, same answer as walking every occurrence.
win = dt.datetime(2028, 5, 1, tzinfo=UTC)
t0 = _t.time()
late = occ("20120102T0900", "FREQ=DAILY;COUNT=6000", window=win)
check(late[-1] == "2028-06-05" and late[0] == "2028-05-01", f"DAILY COUNT=6000 from 2012 ends 2028-06-05 ({late[:1]}…{late[-1:]})")
check(_t.time() - t0 < 0.1, "and quickly")
for dtstart, rule in [("20120102T0900", "FREQ=DAILY;COUNT=6000"), ("20120102T0900", "FREQ=DAILY;INTERVAL=3;BYDAY=MO,FR;COUNT=1500"),
                      ("20150105T0900", "FREQ=WEEKLY;BYDAY=MO,WE;COUNT=1400"), ("20150105T0900", "FREQ=WEEKLY;INTERVAL=2;COUNT=360"),
                      ("20100115T0900", "FREQ=MONTHLY;COUNT=230"), ("20100115T0900", "FREQ=MONTHLY;BYMONTHDAY=1,15;COUNT=450"),
                      ("20100131T0900", "FREQ=MONTHLY;BYDAY=-1FR;COUNT=225")]:
    full = [d for d in occ(dtstart, rule) if d >= "2028-05-01"]
    same(occ(dtstart, rule, window=win)[:len(full) + 1], full, f"skip-ahead matches the full walk for {rule}")

old_count = "BEGIN:VCALENDAR\nBEGIN:VEVENT\nUID:c\nSUMMARY:Counted\nDTSTART:20120102T090000Z\nDTEND:20120102T091500Z\nRRULE:FREQ=DAILY;COUNT=6000\nEND:VEVENT\nEND:VCALENDAR\n"
evs = cal.events_for(old_count, {"name": "T", "color": "#ffffff"}, start, end, local)
check(len(evs) == 90, f"old COUNT series still shows in Dec 2026–Feb 2027 ({len(evs)})")

# ---------------------------------------------------------------- links

def link(desc):
    return cal.find_link({"DESCRIPTION": [({}, desc)]})

same(link("Join<https://teams.microsoft.com/meet/2153817643291?p=fGBnQ0Vx3Z1abc>"),
     "https://teams.microsoft.com/meet/2153817643291?p=fGBnQ0Vx3Z1abc", "new Teams /meet/ link")
same(link("Room: https://zoom.us/my/johnsmith."), "https://zoom.us/my/johnsmith", "Zoom personal room, trailing '.' dropped")
same(link("Webinar https://us06web.zoom.us/w/8123?tk=x;"), "https://us06web.zoom.us/w/8123?tk=x", "Zoom webinar /w/")
same(link("(https://zoom.us/j/98765432100), pass 1"), "https://zoom.us/j/98765432100", "trailing ')' and ',' dropped")
same(link("Zoom: https://www.google.com/url?q=https://us02web.zoom.us/j/81234567890?pwd%3DabcXYZ&sa=D&usg=AOv"),
     "https://us02web.zoom.us/j/81234567890?pwd=abcXYZ", "Google redirect unwrapped and decoded")
same(link("https://zoom.us.evil.example/j/123 https://evilzoom.us/j/1 https://meet.google.com.evil.example/abc "
          "https://teams.microsoft.com.evil.example/l/meetup-join/x https://teams-microsoft.com/l/meetup-join/x "
          "https://www.google.com/url?q=https://evilzoom.us/j/1"), "", "look-alike domains refused")

# ---------------------------------------------------------------- fair cap

def fake(calname, n, start_ms, step):
    return [{"title": f"{calname}{i}", "start": start_ms + i * step, "end": start_ms + i * step + 1,
             "allDay": False, "calendar": calname} for i in range(n)]

now_ms = 10_000_000
busy = fake("A", 2000, now_ms - 500 * 60000, 60000)        # 500 past, 1500 upcoming
quiet = fake("B", 40, now_ms + 1, 3600000) + fake("B", 30, now_ms - 3600000 * 40, 3600000)
kept = cal.cap_events([busy, quiet], now_ms, 800)
check(len(kept) == 800, f"capped at 800 ({len(kept)})")
check(sum(1 for e in kept if e["calendar"] == "B" and e["end"] >= now_ms) == 40, "a quiet calendar keeps all its upcoming events")
check(all(e["end"] >= now_ms for e in kept), "past events go first when there are too many")
check([e["start"] for e in kept] == sorted(e["start"] for e in kept), "still soonest first")
small = cal.cap_events([fake("A", 10, now_ms - 5000, 1000)], now_ms, 800)
check(len(small) == 10, "nothing dropped under the cap")

# ---------------------------------------------------------------- links in the config, errors, cache

check(cal.same_url_key("webcal://Calendar.Google.com/calendar/ical/x/basic.ics")
      == cal.same_url_key("https://calendar.google.com/calendar/ical/x/basic.ics"), "webcal:// and https:// are the same link")
check(cal.guess_name("https://127.0.0.1:8443/x.ics") == "Calendar", "IP hosts get a plain name")
check(cal.guess_name("https://calendar.zoho.eu/ical/x") == "Zoho" and cal.guess_name("https://cal.example.co.uk/x") == "Example",
      "names from host names")
check(cal.http_message(404) == cal.http_message(410) == cal.http_message(417) == cal.DEAD_LINK, "dead-link statuses")
check(cal.http_message(403) == cal.DENIED and cal.http_message(401) == cal.DENIED, "access-denied statuses")
check(cal.MAX_BYTES >= 30_000_000, "30 MB calendars allowed")
try:
    cal._HttpsRedirects().redirect_request(None, None, 302, "", {}, "http://example.com/x.ics")
    check(False, "http:// redirect refused")
except cal.FetchError:
    check(True, "")
try:
    cal._HttpsRedirects().redirect_request(None, None, 302, "", {}, "https://outlook.office365.com/owa/auth/errorFE.aspx?httpCode=404")
    check(False, "Outlook errorFE redirect is a dead link")
except cal.FetchError as e:
    check(str(e) == cal.DEAD_LINK, "Outlook errorFE redirect is a dead link")

import json as _json
import subprocess
import tempfile
with tempfile.TemporaryDirectory() as tmp:
    cal.CACHE = os.path.join(tmp, "cache")
    cal.CONFIG = os.path.join(tmp, "calendars.json")
    dead = "https://127.0.0.1:9/dead.ics"   # nothing listens: fails at once
    path = cal.cache_path(dead)
    with open(path, "w") as f:
        f.write("BEGIN:VCALENDAR\nEND:VCALENDAR\n")
    os.utime(path, (_t.time() - 86400, _t.time() - 86400))
    text, err = cal.fetch(dead)
    check(text and err, f"a failing link keeps its saved copy for a while, with the error ({err})")
    os.utime(path, (_t.time() - 8 * 86400, _t.time() - 8 * 86400))
    text, err = cal.fetch(dead)
    check(not text and err, "a link failing for over 7 days stops showing old events")

    cal.save_config([{"name": "Work", "url": "https://calendar.google.com/calendar/ical/x/basic.ics", "color": "#ffffff"},
                     {"name": "Dead", "url": dead, "color": "#ffffff"}])
    def cli(*args, stdin=""):
        env = dict(os.environ, HOME=tmp, XDG_CACHE_HOME=os.path.join(tmp, "xdg"))
        return subprocess.run([sys.executable, "-I", os.path.join(HERE, "..", "bin", "island-calendar"), *args],
                              input=stdin, capture_output=True, text=True, env=env, timeout=30)
    os.makedirs(os.path.join(tmp, ".config", "omarchy"))
    os.replace(cal.CONFIG, os.path.join(tmp, ".config", "omarchy", "neger7lost-island-calendars.json"))
    r = cli("add", "-", stdin="webcal://CALENDAR.google.com/calendar/ical/x/basic.ics\n")
    check(r.returncode != 0 and "already added" in r.stderr and "Work" in r.stderr, f"duplicate link refused ({r.stderr.strip()})")
    cached = os.path.join(tmp, "xdg", "neger7lost-island", "calendars",
                          cal.hashlib.sha256(dead.encode()).hexdigest()[:24] + ".ics")
    os.makedirs(os.path.dirname(cached), exist_ok=True)
    open(cached, "w").write("BEGIN:VCALENDAR\nEND:VCALENDAR\n")
    r = cli("remove", "Dead")
    names = [c["name"] for c in _json.loads(cli("list").stdout)]
    check(r.returncode == 0 and names == ["Work"] and not os.path.exists(cached), "removing a calendar deletes its cached copy")

print(f"ok - calendar ({n} checks)")

class_name DailyRaid
extends RefCounted
## Maps a moment in time to "which Daily Raid is this": date, number, seed.
##
## Core code never reads the clock. The caller passes in a Unix time
## (Time.get_unix_time_from_system() in the game, a constant in tests), and
## everything here is plain UTC arithmetic.

const EPOCH_DATE := "2027-01-16"  ## UTC date of Daily Raid #1 (launch day).
const SECONDS_PER_DAY := 86400
const SITE := "exhaustednormie.com"


## UTC calendar date "YYYY-MM-DD" for a Unix time.
static func date_from_unix(unix_time: int) -> String:
	return Time.get_date_string_from_unix_time(unix_time)


## Days since 1970-01-01 for a "YYYY-MM-DD" date.
static func day_index(date: String) -> int:
	@warning_ignore("integer_division")
	return Time.get_unix_time_from_datetime_string(date) / SECONDS_PER_DAY


## 1 on launch day, 2 the day after. Zero or negative before launch.
static func raid_number(date: String) -> int:
	return day_index(date) - day_index(EPOCH_DATE) + 1


## Generator seed for a date: 2027-01-16 -> 20270116. Readable in logs and
## JSON-safe. RaidGenerator hashes it, so neighbouring days are unrelated.
static func seed_for_date(date: String) -> int:
	return int(date.replace("-", ""))


## Seconds until the next raid unlocks (00:00 UTC). For the countdown.
static func seconds_until_next(unix_time: int) -> int:
	return SECONDS_PER_DAY - posmod(unix_time, SECONDS_PER_DAY)


## The line the Share button copies. Keep the site on its own line: it is the
## only link a player's friends will ever see.
static func share_text(number: int, percent: int, won: bool) -> String:
	if won:
		return "Exhausted Normie Daily Raid #%d — %d%% Optimal Power 💀\n%s" % [number, percent, SITE]
	return "Exhausted Normie Daily Raid #%d — KIA 💀\n%s" % [number, SITE]

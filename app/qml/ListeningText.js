.pragma library

// The listening stats' words (listening_stats.listening_time, year_recap.counted/plays_text/times_text/period_name/
// total_text), shared by the settings' Stats tab and the recap.

const secondsPerMinute = 60
const minutesPerHour = 60

// Python's round(): halves go to the even neighbour (round(2.5) is 2).
function pythonRound(value) {
	const floor = Math.floor(value)
	const fraction = value - floor
	if (fraction > 0.5)
		return floor + 1
	if (fraction < 0.5)
		return floor
	return floor % 2 === 0 ? floor : floor + 1
}

// Python's f'{count:,}': a comma between each group of three digits.
function grouped(count) {
	const digits = String(Math.abs(Math.trunc(count)))
	const groups = digits.replace(/\B(?=(\d{3})+(?!\d))/g, ",")
	return count < 0 ? "-" + groups : groups
}

function listeningTime(seconds) {
	const minutes = pythonRound(seconds / secondsPerMinute)
	const hours = Math.floor(minutes / minutesPerHour)
	const left = minutes - hours * minutesPerHour
	if (hours === 0)
		return left + " min"
	return left !== 0 ? grouped(hours) + " h " + left + " min" : grouped(hours) + " h"
}

function counted(count, word) {
	return grouped(count) + " " + word + (count === 1 ? "" : "s")
}

function playsText(count) {
	return counted(count, "play")
}

function timesText(count) {
	return count === 1 ? "once" : count === 2 ? "twice" : grouped(count) + " times"
}

// A summary's period: its year, or All time.
function periodName(summary) {
	return summary.year !== null && summary.year !== undefined && summary.year !== 0 ? String(summary.year) : "All time"
}

function totalText(summary) {
	return listeningTime(summary.seconds) + " · " + playsText(summary.plays)
}

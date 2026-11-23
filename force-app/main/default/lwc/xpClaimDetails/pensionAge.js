/**
 * UK State Pension age for the Pension tab of the Claim: worked out from the date of birth and the salutation, the
 * claim has no field for it. Timetable from gov.uk/state-pension-age (Pensions Acts 1995, 2007, 2011 and 2014):
 *
 *   women  born before 6 Apr 1950         60th birthday
 *          6 Apr 1950 to 5 Apr 1953       a fixed day, 6 May 2010 then every 2 months (to 6 Mar 2016)
 *          6 Apr 1953 to 5 Dec 1953       a fixed day, 6 Jul 2016 then every 4 months (to 6 Nov 2018)
 *   men    born before 6 Dec 1953         65th birthday
 *   everyone
 *          6 Dec 1953 to 5 Oct 1954       a fixed day, 6 Mar 2019 then every 2 months (to 6 Sep 2020)
 *          6 Oct 1954 to 5 Apr 1960       66th birthday
 *          6 Apr 1960 to 5 Mar 1961       66 years and 1 to 11 months
 *          6 Mar 1961 to 5 Apr 1977       67th birthday
 *          6 Apr 1977 to 5 Apr 1978       a fixed day, 6 May 2044 then every 2 months (to 6 Mar 2046)
 *          from 6 Apr 1978                68th birthday
 *
 * Each "fixed day" row covers the births from the 6th of a month to the 5th of the next.
 * Reaching it before 6 Apr 2016 = the old (basic) State Pension; from that day on = the new State Pension.
 */

const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const NEW_RULES_FROM = '2016-04-06';
const SAME_FOR_BOTH_FROM = '1953-12-06';

const pad = (n) => String(n).padStart(2, '0');
const iso = (y, m, d) => `${y}-${pad(m)}-${pad(d)}`;
const parts = (s) => s.split('-').map(Number);
const daysIn = (y, m) => new Date(Date.UTC(y, m, 0)).getUTCDate();
const plural = (n, word) => `${n} ${word}${n === 1 ? '' : 's'}`;

function validDate(value) {
    const s = String(value || '').slice(0, 10);
    if (!/^\d{4}-\d{2}-\d{2}$/.test(s)) return null;
    const [y, m, d] = parts(s);
    return m >= 1 && m <= 12 && d >= 1 && d <= daysIn(y, m) ? s : null;
}

// A whole-year birthday. Born 29 Feb: 1 March in a year without one, as the gov.uk calculator does.
function birthday(dob, years) {
    const [y, m, d] = parts(dob);
    const date = m === 2 && d === 29 && daysIn(y + years, 2) === 28 ? iso(y + years, 3, 1) : iso(y + years, m, d);
    return { date, age: { years, months: 0, days: 0 } };
}

// Years and months after the birth; a day the month does not have becomes its last (gov.uk: 31 Jul 1960 -> 30 Nov 2026).
function yearsAndMonths(dob, years, months) {
    const [y, m, d] = parts(dob);
    const t = (y + years) * 12 + (m - 1) + months;
    const yy = Math.floor(t / 12);
    const mm = (t % 12) + 1;
    return { date: iso(yy, mm, Math.min(d, daysIn(yy, mm))), age: { years, months, days: 0 } };
}

// Which "6th to 5th" month the birth falls in, counting from the 6th of startMonth / startYear (0 = the first).
function period(dob, startYear, startMonth) {
    const [y, m, d] = parts(dob);
    return (y - startYear) * 12 + (d < 6 ? m - 1 : m) - startMonth;
}

// A fixed day: the 6th, `months` after startMonth / startYear. The age on that day is counted from the birth.
function fixedDay(dob, startYear, startMonth, months) {
    const t = startYear * 12 + (startMonth - 1) + months;
    const yy = Math.floor(t / 12);
    const mm = (t % 12) + 1;
    const [y, m, d] = parts(dob);
    let years = yy - y;
    let mo = mm - m;
    let days = 6 - d;
    if (days < 0) {
        mo -= 1;
        days += mm === 1 ? 31 : daysIn(yy, mm - 1);
    }
    if (mo < 0) {
        years -= 1;
        mo += 12;
    }
    return { date: iso(yy, mm, 6), age: { years, months: mo, days } };
}

/** 'M' / 'F' from the salutation; null when it does not say (Dr, Prof, blank). */
export function sexOfTitle(title) {
    const t = String(title || '').toLowerCase().replace(/[^a-z]/g, '');
    if (['mr', 'sir', 'master', 'lord'].includes(t)) return 'M';
    if (['mrs', 'ms', 'miss', 'lady', 'dame'].includes(t)) return 'F';
    return null;
}

/** { date: 'YYYY-MM-DD', age: { years, months, days } } for a birth date and 'M' / 'F'; null without a valid date. */
export function statePensionAge(dobValue, sex) {
    const dob = validDate(dobValue);
    if (!dob) return null;
    if (dob < SAME_FOR_BOTH_FROM) {
        if (sex !== 'F') return birthday(dob, 65);
        if (dob < '1950-04-06') return birthday(dob, 60);
        if (dob < '1953-04-06') return fixedDay(dob, 2010, 5, 2 * period(dob, 1950, 4));
        return fixedDay(dob, 2016, 7, 4 * period(dob, 1953, 4));
    }
    if (dob < '1954-10-06') return fixedDay(dob, 2019, 3, 2 * period(dob, 1953, 12));
    if (dob < '1960-04-06') return birthday(dob, 66);
    if (dob < '1961-03-06') return yearsAndMonths(dob, 66, period(dob, 1960, 4) + 1);
    if (dob < '1977-04-06') return birthday(dob, 67);
    if (dob < '1978-04-06') return fixedDay(dob, 2044, 5, 2 * period(dob, 1977, 4));
    return birthday(dob, 68);
}

export function ageText(age) {
    if (!age.months && !age.days) return String(age.years);
    const out = [plural(age.years, 'year')];
    if (age.months) out.push(plural(age.months, 'month'));
    if (age.days) out.push(plural(age.days, 'day'));
    return out.join(', ');
}

export function dateText(isoDate) {
    const [y, m, d] = parts(isoDate);
    return `${d} ${MONTHS[m - 1]} ${y}`;
}

export const rulesText = (isoDate) => (isoDate < NEW_RULES_FROM ? 'Old State Pension (reached before 6 Apr 2016)' : 'New State Pension (from 6 Apr 2016)');

/**
 * The read-only lines of Pension > State Pension: { rows: [{ key, label, text }], note }.
 * A birth before 6 Dec 1953 needs the sex; when the salutation does not say, both answers are shown.
 */
export function pensionAgeFacts(dobValue, title, todayIso) {
    const dob = validDate(dobValue);
    if (!dob) {
        return { rows: [{ key: 'age', label: 'State Pension age', text: 'Needs the date of birth (Client tab)' }], note: '' };
    }
    const sex = sexOfTitle(title);
    const both = !sex && dob < SAME_FOR_BOTH_FROM;
    const cases = both ? [{ who: 'man', spa: statePensionAge(dob, 'M') }, { who: 'woman', spa: statePensionAge(dob, 'F') }] : [{ who: '', spa: statePensionAge(dob, sex) }];
    const each = (fn) => {
        const texts = cases.map((c) => fn(c.spa));
        if (texts.every((t) => t === texts[0])) return texts[0];
        return cases.map((c, i) => `${texts[i]} (${c.who})`).join(' · ');
    };
    const reached = cases.every((c) => c.spa.date <= todayIso);
    const reaches = cases.every((c) => c.spa.date > todayIso);
    return {
        rows: [
            { key: 'age', label: 'State Pension age', text: each((s) => ageText(s.age)) },
            { key: 'date', label: reached ? 'Reached State Pension age' : reaches ? 'Reaches State Pension age' : 'State Pension age date', text: each((s) => dateText(s.date)) },
            { key: 'rules', label: 'State Pension rules', text: each((s) => rulesText(s.date)) },
        ],
        note: both
            ? 'Worked out from the date of birth on the UK timetable. The salutation does not say man or woman, so both are shown.'
            : 'Worked out from the date of birth and the salutation, on the UK State Pension age timetable.',
    };
}
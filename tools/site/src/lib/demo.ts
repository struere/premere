// Premere.parseChord, for the browser. keys.json lists every name it accepts.
import KEYS from './keys.json' with { type: 'json' };

const NAMES: Record<string, string> = KEYS;
const CTRL = 1;
const SHIFT = 2;
const ALT = 4;
const META = 8;

const MODIFIERS: Record<string, number> = {
	ctrl: CTRL,
	control: CTRL,
	ctl: CTRL,
	shift: SHIFT,
	alt: ALT,
	option: ALT,
	opt: ALT,
	meta: META,
	cmd: META,
	command: META,
	super: META,
	win: META,
	windows: META,
};

export interface Chord {
	mask: number;
	parts: string[];
	canonical: string;
}

export function makeChord(mask: number, key: string): Chord {
	const parts: string[] = [];
	if (mask & CTRL) parts.push('Ctrl');
	if (mask & SHIFT) parts.push('Shift');
	if (mask & ALT) parts.push('Alt');
	if (mask & META) parts.push('Meta');
	parts.push(key);
	return { mask, parts, canonical: parts.join('+') };
}

/** Throws with the same message as the library. */
export function parseChord(chord: string): Chord {
	const fail = (message: string): never => {
		throw new Error(`Premere.parseChord: ${message}`);
	};
	const text = chord.trim();
	if (text === '') fail('chord string is empty');
	const tokens = text.split('+');
	let mask = 0;
	for (const [i, raw] of tokens.entries()) {
		const token = raw.trim();
		const name = token.toLowerCase();
		const last = i === tokens.length - 1;
		if (token === '') fail(last ? `missing key in "${chord}"` : `empty token in "${chord}"`);
		const bit = Object.hasOwn(MODIFIERS, name) ? MODIFIERS[name] : 0;
		if (last) {
			if (bit) fail(`missing key (ended with modifier "${token}") in "${chord}"`);
			if (!Object.hasOwn(NAMES, name)) fail(`unknown key "${token}" in "${chord}"`);
			return makeChord(mask, NAMES[name]);
		}
		if (!bit) fail(`invalid modifier "${token}" in "${chord}"`);
		if (mask & bit) fail(`duplicate modifier "${token}" in "${chord}"`);
		mask |= bit;
	}
	return fail('chord string is empty');
}

const DIGITS = ['Zero', 'One', 'Two', 'Three', 'Four', 'Five', 'Six', 'Seven', 'Eight', 'Nine'];
const CODES: Record<string, string> = {
	Equal: '=',
	BracketLeft: '[',
	BracketRight: ']',
	Backslash: '\\',
	Backquote: '`',
	ArrowLeft: 'Left',
	ArrowRight: 'Right',
	ArrowUp: 'Up',
	ArrowDown: 'Down',
	Enter: 'Return',
	NumpadEnter: 'KeypadEnter',
	NumpadAdd: 'KeypadPlus',
	NumpadSubtract: 'KeypadMinus',
	NumpadMultiply: 'KeypadMultiply',
	NumpadDivide: 'KeypadDivide',
	NumpadDecimal: 'KeypadPeriod',
	ShiftLeft: 'LeftShift',
	ShiftRight: 'RightShift',
	ControlLeft: 'LeftControl',
	ControlRight: 'RightControl',
	AltLeft: 'LeftAlt',
	AltRight: 'RightAlt',
	MetaLeft: 'LeftMeta',
	MetaRight: 'RightMeta',
};

/** The chord a browser key press stands for, or null if Roblox has no such key. */
export function chordFromEvent(e: Pick<KeyboardEvent, 'code' | 'ctrlKey' | 'shiftKey' | 'altKey' | 'metaKey'>): Chord | null {
	const letter = /^Key([A-Z])$/.exec(e.code);
	const digit = /^(Digit|Numpad)(\d)$/.exec(e.code);
	const name = letter ? letter[1] : digit ? (digit[1] === 'Numpad' ? 'Keypad' : '') + DIGITS[Number(digit[2])] : (CODES[e.code] ?? e.code);
	const key = NAMES[name.toLowerCase()];
	if (!key) return null;
	let mask = (e.ctrlKey ? CTRL : 0) | (e.shiftKey ? SHIFT : 0) | (e.altKey ? ALT : 0) | (e.metaKey ? META : 0);
	// Like the router: a modifier key does not count as its own modifier.
	const own = /^(Control|Shift|Alt|Meta)(?:Left|Right)$/.exec(e.code);
	if (own) mask &= ~{ Control: CTRL, Shift: SHIFT, Alt: ALT, Meta: META }[own[1] as 'Control']!;
	return makeChord(mask, key);
}

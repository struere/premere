// Everything on the site that is specific to this library.
// Benchmark ids match the first column of the table in docs/DESIGN.md.
export const LIBRARY = {
	id: 'premere',
	name: 'Premere',
	title: 'Shortcuts, key capture & drags for Roblox',
	description: 'Strictly typed keyboard shortcuts, key capture and drag gestures for Roblox and Luau.',
	summary:
		'Premere is an input library for Roblox. Write shortcuts as text, decide which one wins when several match, let players rebind keys, and drag with mouse or touch.',
	gettingStarted: 'Install Premere, bind a shortcut, capture a key and recognize a drag.',
	design: 'Chord parsing, binding order, and how a drag is told apart from a tap or scroll.',
	tabs: ['Shortcuts', 'With Purgare', 'Key capture', 'Drag'],
	readings: [
		{ label: 'Parse a chord', benchmark: 'parseChord (8 chords rotating)' },
		{ label: 'Run a binding', benchmark: 'router:Dispatch (32 binds, hit)' },
		{ label: 'Ignore a key', benchmark: 'router InputBegan (32 binds, miss)' },
	],
	benchmarks: {
		'parseChord (8 chords rotating)': 'Parse a chord',
		'matchesChord (ParsedChord, hit)': 'Compare, match',
		'matchesChord (ParsedChord, miss)': 'Compare, no match',
		'router:Dispatch (32 binds, hit)': 'Dispatch, match',
		'router:Dispatch (32 binds, miss)': 'Dispatch, no match',
		'router InputBegan (32 binds, hit)': 'Key press, match',
		'router InputBegan (32 binds, miss)': 'Key press, no match',
	},
	capabilitiesTitle: 'What Premere takes care of',
	capabilities: [
		{
			title: 'One clear winner',
			text: 'Higher priority wins, and the newest binding wins a tie. Named contexts, such as an open modal, switch whole sets of shortcuts on and off.',
		},
		{
			title: 'Typing is left alone',
			text: 'Shortcuts are ignored while a TextBox has focus or the game has already used the input, unless a binding opts in.',
		},
		{
			title: 'Touch drags that still scroll',
			text: 'A mouse drag starts after a few pixels. A touch drag starts after a short hold, so a quick swipe keeps scrolling. The click that follows a drag can be ignored.',
		},
		{
			title: 'Nothing connected at rest',
			text: 'A router listens only while it has bindings, a capture only while waiting for a key, and a drag only while pressed. Errors in your callbacks are isolated.',
		},
	],
};

export const ECOSYSTEM = [
	{ id: 'celer', name: 'Celer', role: 'Networking' },
	{ id: 'nuntiare', name: 'Nuntiare', role: 'Signals' },
	{ id: 'purgare', name: 'Purgare', role: 'Cleanup' },
	{ id: 'servare', name: 'Servare', role: 'Collections' },
	{ id: 'indicare', name: 'Indicare', role: 'Mouse' },
	{ id: 'fluere', name: 'Fluere', role: 'Reactive state' },
	{ id: 'movere', name: 'Movere', role: 'Animation' },
	{ id: 'premere', name: 'Premere', role: 'Input' },
	{ id: 'volvere', name: 'Volvere', role: 'Virtual lists' },
	{ id: 'tingere', name: 'Tingere', role: 'Color' },
	{ id: 'condere', name: 'Condere', role: 'Config' },
];

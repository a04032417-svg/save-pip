// SS-F11a CI stand-in for the Playgama relay (bridge.multiplayer), loaded by tests/web_online.py as a
// Playwright init script. It never ships: the real SDK's relay needs the owner's SaaS public token.
// Same API surface as Bridge v2.5's multiplayer module, between tabs of one browser through a
// BroadcastChannel. Each message waits 20-120 ms at random but never overtakes an earlier one from
// the same sender, like the real WebSocket relay. window.fakeRelayUnclean = true makes the tab
// vanish without a word (an unclean disconnect).
(() => {
  const channel = new BroadcastChannel('sketch-fake-relay');
  const me = 'p' + Math.random().toString(36).slice(2, 10);
  const listeners = {};
  let room = null; // {id, host, players: [ids], open, maxPlayers} as this tab knows it
  let state = 'disconnected';
  let nextAt = 0;
  const pending = {}; // request id -> {resolve, reject, timer}

  const silent = () => Boolean(window.fakeRelayUnclean);
  const emit = (name, payload) => (listeners[name] || []).slice().forEach((cb) => cb(payload));
  const player = (id) => ({ id, name: id, isHost: !!room && room.host === id, isConnected: true, properties: {} });
  const post = (message) => { if (!silent()) channel.postMessage({ ...message, from: me }); };
  const setState = (value) => { if (state !== value) { state = value; emit('multiplayer_state_changed', value); } };
  const fail = (code) => Object.assign(new Error(code), { code });
  const request = (message, timeout) => new Promise((resolve, reject) => {
    const id = Math.random().toString(36).slice(2);
    pending[id] = { resolve, reject, timer: setTimeout(() => { delete pending[id]; reject(fail('TIMEOUT')); }, timeout) };
    post({ ...message, request: id });
  });

  function enter(next) {
    const before = room ? room.players.slice() : [];
    room = next;
    setState('connected');
    for (const id of room.players) if (!before.includes(id) && id !== me) emit('multiplayer_player_joined', player(id));
  }

  function hostRoster() {
    post({ kind: 'roster', room: { ...room, players: room.players.slice() } });
  }

  channel.onmessage = ({ data: m }) => {
    if (silent()) return;
    if (m.to && m.to !== me) return;
    switch (m.kind) {
      case 'reply': {
        const waiter = pending[m.request];
        if (!waiter) return;
        delete pending[m.request];
        clearTimeout(waiter.timer);
        m.error ? waiter.reject(fail(m.error)) : waiter.resolve(m.room);
        return;
      }
      case 'join': // to the host of the asked room
      case 'find': {
        if (!room || room.host !== me || (m.kind === 'join' && m.code !== room.id)) return;
        if (m.kind === 'find' && (!room.open || room.players.length >= room.maxPlayers)) return;
        let error = null;
        if (!room.open) error = 'MULTIPLAYER_ROOM_CLOSED';
        else if (room.players.length >= room.maxPlayers) error = 'MULTIPLAYER_ROOM_FULL';
        if (!error && !room.players.includes(m.from)) {
          room.players.push(m.from);
          emit('multiplayer_player_joined', player(m.from));
          hostRoster();
        }
        post({ kind: 'reply', to: m.from, request: m.request, error, room: error ? null : { ...room, players: room.players.slice() } });
        return;
      }
      case 'roster':
        if (room && room.id === m.room.id && m.from === room.host) enter(m.room);
        return;
      case 'leave': {
        if (!room || !room.players.includes(m.from)) return;
        room.players = room.players.filter((id) => id !== m.from);
        emit('multiplayer_player_left', player(m.from));
        if (!room) return; // the game left the room while handling player_left
        if (m.from === room.host) {
          room.host = room.players[0] || null; // the SDK picks a new host; the game does not migrate
          emit('multiplayer_host_changed', room.host ? player(room.host) : null);
        }
        return;
      }
      case 'msg': {
        if (!room || m.room !== room.id || !room.players.includes(m.from)) return;
        const wanted = m.target === 'others' || (m.target === 'host' && room.host === me) || m.target === me;
        if (!wanted) return;
        // One FIFO per tab: a random delay, but never out of order (two timers due in the same
        // millisecond could otherwise fire the later message first).
        nextAt = Math.max(nextAt, performance.now() + 20 + Math.random() * 100);
        inbox.push({ due: nextAt, message: { type: m.type, data: m.data, from: m.from } });
        if (inbox.length === 1) pump();
        return;
      }
    }
  };

  const inbox = [];
  function pump() {
    if (!inbox.length) return;
    setTimeout(() => {
      while (inbox.length && inbox[0].due <= performance.now() + 1) {
        const { message } = inbox.shift();
        if (room && !silent()) emit('multiplayer_message_received', message);
      }
      pump();
    }, Math.max(0, inbox[0].due - performance.now()));
  }

  window.addEventListener('pagehide', () => mp.leaveRoom());

  const code = () => Array.from({ length: 6 }, () => 'ABCDEFGHJKLMNPQRSTUVWXYZ'[Math.floor(Math.random() * 24)]).join('');

  const mp = {
    get isSupported() { return true; },
    get state() { return state; },
    get isInRoom() { return !!room; },
    get isHost() { return !!room && room.host === me; },
    get playerId() { return room ? me : null; },
    get hostId() { return room ? room.host : null; },
    get roomId() { return room ? room.id : null; },
    get room() { return room ? { id: room.id, type: 'relay', maxPlayers: room.maxPlayers, isOpen: room.open, isVisible: false, hostId: room.host, properties: {} } : null; },
    get players() { return room ? room.players.map(player) : []; },
    get isInviteSupported() { return false; },
    get launchRoomId() { return null; },
    get syncState() { return {}; },
    on(name, cb) { (listeners[name] = listeners[name] || []).push(cb); },
    off(name, cb) { listeners[name] = (listeners[name] || []).filter((x) => x !== cb); },
    async createRoom(options = {}) {
      if (room) throw fail('MULTIPLAYER_ALREADY_IN_ROOM');
      setState('connecting');
      enter({ id: code(), host: me, players: [me], open: options.isOpen ?? true, maxPlayers: options.maxPlayers || 4 });
      return room.id;
    },
    async joinRoom(id) {
      if (room) throw fail('MULTIPLAYER_ALREADY_IN_ROOM');
      setState('connecting');
      try {
        enter(await request({ kind: 'join', code: String(id).trim().toUpperCase() }, 1500));
      } catch (error) {
        setState('disconnected');
        throw error.code === 'TIMEOUT' ? fail('MULTIPLAYER_ROOM_NOT_FOUND') : error;
      }
    },
    async joinOrCreateRoom(options = {}) {
      if (room) throw fail('MULTIPLAYER_ALREADY_IN_ROOM');
      setState('connecting');
      try {
        enter(await request({ kind: 'find' }, 800));
        return room.id;
      } catch (error) {
        setState('disconnected');
        return mp.createRoom(options);
      }
    },
    async getRooms() { return []; },
    async getRegions() { return []; },
    inviteToRoom() { return Promise.reject(fail('MULTIPLAYER_NOT_SUPPORTED')); },
    leaveRoom() {
      if (!room) return;
      post({ kind: 'leave' });
      room = null;
      setState('disconnected');
      emit('multiplayer_room_left', 'left');
    },
    setRegion() {},
    setRoomOpen(value) {
      if (room && room.host === me) { room.open = Boolean(value); hostRoster(); window.fakeRelayOpen = room.open; }
    },
    setRoomVisible() {},
    setRoomProperties() {},
    setPlayerProperties() {},
    send(type, data, options = {}) {
      if (!room) return;
      window.fakeRelaySent = (window.fakeRelaySent || 0) + 1;
      post({ kind: 'msg', room: room.id, target: options.to || 'others', type, data: JSON.parse(JSON.stringify(data ?? null)) });
    },
    setSyncState() {},
  };

  // The game's Bridge wrapper reads window.bridge.multiplayer once the SDK has initialised.
  let real;
  Object.defineProperty(window, 'bridge', {
    configurable: true,
    get() { return real; },
    set(value) {
      real = value;
      if (value) Object.defineProperty(value, 'multiplayer', { value: mp, configurable: true });
    },
  });
  window.fakeRelayId = me;
})();

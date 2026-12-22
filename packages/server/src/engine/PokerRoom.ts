import crypto from 'node:crypto';
import {
  type ActionLogEntry,
  type Card,
  type EvaluatedHand,
  type HandWinnerInfo,
  type PlayerActionPayload,
  type PlayerActionType,
  type PlayerStatus,
  type PotView,
  type RoomConfig,
  type RoomSnapshot,
  type SeatPlayerView,
  type SpectatorView,
  type Street,
  type WinnerEntry,
  type BotLevel,
  type BotStylePick,
  DEFAULT_BOT_PROFILE,
  botLevelLabel,
  botStyleLabel,
  isBotLevel,
  isBotStylePick,
  calculatePots,
  createDeck,
  evaluateBestHand,
  shuffleDeck,
} from '@poker/shared';
import {
  BOT_NAMES,
  type BotMoodEvent,
  type BotStyle,
  createBotStyle,
  decideBotAction,
  markBotHandStart,
  profileOf,
  updateBotMood,
} from './bot.js';

export interface InternalPlayer {
  id: string;
  name: string;
  avatarId: number;
  characterId: number;
  reconnectToken: string;
  seatIndex: number | null;
  chips: number;
  totalBuyIn: number;
  pendingRebuy: number;
  betThisStreet: number;
  totalBetThisHand: number;
  status: PlayerStatus;
  connected: boolean;
  cards: Card[];
  lastAction?: {
    type: PlayerActionType | 'sb' | 'bb' | 'ante';
    amount?: number;
    handId: number;
  };
  hasShownCards: boolean;
  /** Server-driven computer player */
  bot?: BotStyle;
}

export interface PokerRoomOptions {
  roomCode: string;
  config: RoomConfig;
  onBroadcast: () => void;
  randomInt?: (maxExclusive: number) => number;
  runoutStepMs?: number;
  nextHandDelayMs?: number;
  /** Bot "thinking" time per decision; defaults to a human-looking 1–3 s, longer for big calls */
  botThinkMs?: (ctx: BotThinkContext) => number;
}

const DEFAULT_RUNOUT_STEP_MS = 2200;
const DEFAULT_NEXT_HAND_DELAY_MS = 14500;
const MAX_ACTION_LOG = 30;
const CHARACTER_COUNT = 8;
const AVATAR_COUNT = 12;

export interface BotThinkContext {
  newStreet: boolean;
  /** The bot's own pace: < 1 quick, > 1 deliberate */
  tempo: number;
  /** Price to continue relative to the pot (0 when checking is free) */
  pressure: number;
}

function defaultBotThinkMs({ newStreet, tempo, pressure }: BotThinkContext): number {
  let ms = (800 + Math.random() * 1400) * tempo;
  // Give the board reveal on the client time to land before the bot acts
  if (newStreet) ms += 900;
  // Big decisions take longer, and now and then someone just tanks
  if (pressure > 0.4) ms += 600 + Math.random() * 1400 * Math.min(1.5, pressure);
  if (Math.random() < 0.06) ms += 2000 + Math.random() * 2500;
  return ms;
}

const MOOD_LINES: Record<Exclude<BotMoodEvent, null>, string[]> = {
  tilted: ['输红了眼', '有点上头了', '脸色不太好看', '把筹码拍得啪啪响'],
  calmed: ['冷静下来了', '深呼吸，回过神来', '不再赌气了'],
  hot: ['手感正热', '越打越来劲', '哼起了小曲'],
};

function clampCharacter(id: unknown): number {
  const n = Math.floor(Number(id));
  return Number.isFinite(n) && n >= 0 && n < CHARACTER_COUNT ? n : 0;
}

export class PokerRoom {
  public readonly roomCode: string;
  public config: RoomConfig;
  public hostId = '';
  public handNumber = 0;
  public street: Street = 'waiting';
  public dealerSeat: number | null = null;
  public sbSeat: number | null = null;
  public bbSeat: number | null = null;
  public actingSeat: number | null = null;
  public turnDeadline: number | null = null;
  public turnDurationMs: number | null = null;
  public communityCards: Card[] = [];
  public currentHighestBet = 0;
  public minRaiseIncrement = 0;
  public showdownResults: HandWinnerInfo[] | null = null;
  public nextHandAt: number | null = null;
  public actionLog: ActionLogEntry[] = [];

  private playersById = new Map<string, InternalPlayer>();
  private tokenToPlayerId = new Map<string, string>();
  private seats: Array<InternalPlayer | null>;
  private deck: Card[] = [];
  private actedPlayerIds = new Set<string>();
  private fullRaiseLockoutIds = new Set<string>();
  private revealedAll = false;
  private isRunoutInProgress = false;
  private handWinnerIds = new Set<string>();

  private turnTimer: ReturnType<typeof setTimeout> | null = null;
  private runoutTimer: ReturnType<typeof setTimeout> | null = null;
  private nextHandTimer: ReturnType<typeof setTimeout> | null = null;
  private botTimer: ReturnType<typeof setTimeout> | null = null;
  /** Auto-deal stopped because no human is connected; resumes on reconnect */
  private pausedForNoHumans = false;

  private readonly onBroadcast: () => void;
  private readonly randomInt: (maxExclusive: number) => number;
  private readonly runoutStepMs: number;
  private readonly nextHandDelayMs: number;
  private readonly botThinkMs: (ctx: BotThinkContext) => number;

  constructor(options: PokerRoomOptions) {
    this.roomCode = options.roomCode;
    this.config = this.sanitizeConfig(options.config);
    this.seats = Array.from({ length: this.config.maxPlayers }, () => null);
    this.onBroadcast = options.onBroadcast;
    this.randomInt = options.randomInt ?? ((max) => crypto.randomInt(max));
    this.runoutStepMs = options.runoutStepMs ?? DEFAULT_RUNOUT_STEP_MS;
    this.nextHandDelayMs = options.nextHandDelayMs ?? DEFAULT_NEXT_HAND_DELAY_MS;
    this.botThinkMs = options.botThinkMs ?? defaultBotThinkMs;
  }

  private sanitizeConfig(raw: RoomConfig): RoomConfig {
    const maxPlayers = Math.max(2, Math.min(9, Math.floor(raw.maxPlayers || 9)));
    const initialChips = Math.max(100, Math.min(10_000_000, Math.floor(raw.initialChips || 2000)));
    const smallBlind = Math.max(1, Math.min(initialChips, Math.floor(raw.smallBlind || 10)));
    const bigBlind = Math.max(smallBlind * 2, Math.min(initialChips, Math.floor(raw.bigBlind || smallBlind * 2)));
    const ante = Math.max(0, Math.min(bigBlind, Math.floor(raw.ante || 0)));
    const turnSeconds = Math.max(0, Math.min(120, Math.floor(raw.turnSeconds ?? 30)));
    return { maxPlayers, initialChips, smallBlind, bigBlind, ante, turnSeconds };
  }

  public destroy(): void {
    this.clearTimers();
  }

  private clearTimers(): void {
    if (this.turnTimer) {
      clearTimeout(this.turnTimer);
      this.turnTimer = null;
    }
    if (this.runoutTimer) {
      clearTimeout(this.runoutTimer);
      this.runoutTimer = null;
    }
    if (this.nextHandTimer) {
      clearTimeout(this.nextHandTimer);
      this.nextHandTimer = null;
    }
    this.clearBotTimer();
    this.turnDeadline = null;
    this.turnDurationMs = null;
  }

  private clearBotTimer(): void {
    if (this.botTimer) {
      clearTimeout(this.botTimer);
      this.botTimer = null;
    }
  }

  private addLog(text: string, tone: ActionLogEntry['tone'] = 'normal'): void {
    this.actionLog.unshift({
      id: `${Date.now()}-${Math.random().toString(36).slice(2, 7)}`,
      text,
      timestamp: Date.now(),
      tone,
    });
    if (this.actionLog.length > MAX_ACTION_LOG) {
      this.actionLog.length = MAX_ACTION_LOG;
    }
  }

  /** Humans in the room; bots alone don't keep a room alive. */
  public getPlayerCount(): number {
    let n = 0;
    for (const p of this.playersById.values()) if (!p.bot) n++;
    return n;
  }

  private hasConnectedHuman(): boolean {
    for (const p of this.playersById.values()) if (!p.bot && p.connected) return true;
    return false;
  }

  public addPlayer(params: {
    name: string;
    avatarId: number;
    characterId?: number;
    seatIndex?: number;
    buyInAmount?: number;
    isHost?: boolean;
    bot?: BotStyle;
  }): InternalPlayer {
    const cleanName = params.name.trim().slice(0, 16) || '玩家';
    const playerId = crypto.randomUUID();
    const reconnectToken = crypto.randomBytes(16).toString('hex');

    let targetSeat: number | null = null;
    if (
      params.seatIndex !== undefined &&
      params.seatIndex >= 0 &&
      params.seatIndex < this.config.maxPlayers &&
      this.seats[params.seatIndex] === null
    ) {
      targetSeat = params.seatIndex;
    } else {
      const firstEmpty = this.seats.findIndex((s) => s === null);
      if (firstEmpty !== -1) {
        targetSeat = firstEmpty;
      }
    }

    const buyIn = Math.max(
      this.config.bigBlind,
      Math.min(10_000_000, Math.floor(params.buyInAmount ?? this.config.initialChips)),
    );

    const player: InternalPlayer = {
      id: playerId,
      name: cleanName,
      avatarId: Math.max(0, Math.min(11, Math.floor(params.avatarId || 0))),
      characterId: clampCharacter(params.characterId),
      reconnectToken,
      seatIndex: targetSeat,
      chips: targetSeat !== null ? buyIn : 0,
      totalBuyIn: targetSeat !== null ? buyIn : 0,
      pendingRebuy: 0,
      betThisStreet: 0,
      totalBetThisHand: 0,
      status: 'waiting_next_hand',
      connected: true,
      cards: [],
      hasShownCards: false,
      bot: params.bot,
    };

    this.playersById.set(playerId, player);
    if (!player.bot) this.tokenToPlayerId.set(reconnectToken, playerId);

    if (!player.bot && (params.isHost || !this.hostId)) {
      this.hostId = playerId;
    }

    if (targetSeat !== null) {
      this.seats[targetSeat] = player;
      this.addLog(`${player.name} 携带 ${buyIn} 筹码入座 ${targetSeat + 1} 号位`, 'gold');
    } else {
      this.addLog(`${player.name} 加入房间观战`);
    }

    this.onBroadcast();
    return player;
  }

  public reconnectPlayer(reconnectToken: string): InternalPlayer | null {
    const playerId = this.tokenToPlayerId.get(reconnectToken);
    if (!playerId) return null;
    const player = this.playersById.get(playerId);
    if (!player) return null;
    player.connected = true;
    if (this.pausedForNoHumans) {
      this.pausedForNoHumans = false;
      this.scheduleNextHand(3000);
    }
    this.onBroadcast();
    return player;
  }

  /** Host seats a computer player. Seat defaults to the first empty one. */
  public addBot(
    requesterId: string,
    seatIndex?: number,
    profile?: { level?: BotLevel; style?: BotStylePick },
  ): { ok: boolean; error?: string; playerId?: string } {
    if (requesterId !== this.hostId) return { ok: false, error: '只有房主可以添加机器人' };
    const seat =
      seatIndex !== undefined && seatIndex >= 0 && seatIndex < this.config.maxPlayers
        ? seatIndex
        : this.seats.findIndex((s) => s === null);
    if (seat < 0 || this.seats[seat] !== null) {
      return { ok: false, error: seatIndex === undefined ? '座位已满' : '该座位已被占用' };
    }
    const taken = new Set(Array.from(this.playersById.values(), (p) => p.name));
    const free = BOT_NAMES.filter((n) => !taken.has(n));
    const name = free.length > 0 ? free[this.randomInt(free.length)] : `机器人${this.randomInt(900) + 100}`;
    const bot = this.addPlayer({
      name,
      avatarId: this.randomInt(AVATAR_COUNT),
      characterId: this.randomInt(CHARACTER_COUNT),
      seatIndex: seat,
      buyInAmount: this.config.initialChips,
      bot: createBotStyle(this.cleanBotProfile(profile)),
    });
    return { ok: true, playerId: bot.id };
  }

  private cleanBotProfile(profile?: { level?: unknown; style?: unknown }): { level: BotLevel; style: BotStylePick } {
    return {
      level: isBotLevel(profile?.level) ? profile.level : DEFAULT_BOT_PROFILE.level,
      style: isBotStylePick(profile?.style) ? profile.style : DEFAULT_BOT_PROFILE.style,
    };
  }

  /** Host changes a seated bot's level and style; applies from its next decision. */
  public configureBot(
    requesterId: string,
    botId: string,
    profile: { level?: unknown; style?: unknown },
  ): { ok: boolean; error?: string } {
    if (requesterId !== this.hostId) return { ok: false, error: '只有房主可以调整机器人' };
    const bot = this.playersById.get(botId);
    if (!bot?.bot) return { ok: false, error: '该玩家不是机器人' };
    bot.bot = createBotStyle(this.cleanBotProfile(profile));
    this.addLog(`${bot.name} 调整为 ${botLevelLabel(bot.bot.level)}·${botStyleLabel(bot.bot.styleId)}`, 'gold');
    this.onBroadcast();
    return { ok: true };
  }

  public removeBot(requesterId: string, botId: string): { ok: boolean; error?: string } {
    if (requesterId !== this.hostId) return { ok: false, error: '只有房主可以移除机器人' };
    const bot = this.playersById.get(botId);
    if (!bot?.bot) return { ok: false, error: '该玩家不是机器人' };
    return this.leaveRoom(botId);
  }

  public setPlayerDisconnected(playerId: string): void {
    const player = this.playersById.get(playerId);
    if (!player) return;
    player.connected = false;
    this.onBroadcast();
  }

  public leaveRoom(playerId: string): { ok: boolean; error?: string } {
    const player = this.playersById.get(playerId);
    if (!player) return { ok: false, error: '玩家不在房间内' };

    // If player is active in current hand, auto-fold them before removing
    if (
      player.seatIndex !== null &&
      this.street !== 'waiting' &&
      this.street !== 'showdown' &&
      player.status === 'active'
    ) {
      if (this.actingSeat === player.seatIndex) {
        this.handleAction(playerId, { type: 'fold' });
      } else {
        player.status = 'folded';
        this.addLog(`${player.name} 离开房间并弃牌`);
      }
    }

    if (player.seatIndex !== null) {
      this.seats[player.seatIndex] = null;
    }

    this.playersById.delete(playerId);
    this.tokenToPlayerId.delete(player.reconnectToken);
    this.addLog(`${player.name} 离开了房间`);

    if (this.hostId === playerId) {
      const humans = Array.from(this.playersById.values()).filter((p) => !p.bot);
      const nextHost = humans.find((p) => p.connected) ?? humans[0];
      this.hostId = nextHost ? nextHost.id : '';
      if (nextHost) {
        this.addLog(`${nextHost.name} 成为新房主`, 'gold');
      }
    }

    if (this.getPlayerCount() === 0) {
      // Only bots remain: nobody to play for, stop the table
      this.clearTimers();
      this.onBroadcast();
      return { ok: true };
    }

    if (this.street !== 'waiting' && this.street !== 'showdown') {
      this.checkPostRemovalProgress();
    }

    this.onBroadcast();
    return { ok: true };
  }

  public sitDown(
    playerId: string,
    seatIndex: number,
    buyInAmount?: number,
  ): { ok: boolean; error?: string } {
    const player = this.playersById.get(playerId);
    if (!player) return { ok: false, error: '玩家不存在' };
    if (seatIndex < 0 || seatIndex >= this.config.maxPlayers) {
      return { ok: false, error: '座位号无效' };
    }
    if (this.seats[seatIndex] !== null) {
      return { ok: false, error: '该座位已被占用' };
    }
    if (player.seatIndex !== null) {
      return { ok: false, error: '您已经在座位上了' };
    }

    const buyIn = Math.max(
      this.config.bigBlind,
      Math.min(10_000_000, Math.floor(buyInAmount ?? this.config.initialChips)),
    );

    player.seatIndex = seatIndex;
    player.chips = buyIn;
    player.totalBuyIn += buyIn;
    player.pendingRebuy = 0;
    player.betThisStreet = 0;
    player.totalBetThisHand = 0;
    player.cards = [];
    player.status = 'waiting_next_hand';
    this.seats[seatIndex] = player;

    this.addLog(`${player.name} 携带 ${buyIn} 筹码入座 ${seatIndex + 1} 号位`, 'gold');
    this.onBroadcast();
    return { ok: true };
  }

  public standUp(playerId: string): { ok: boolean; error?: string } {
    const player = this.playersById.get(playerId);
    if (!player) return { ok: false, error: '玩家不存在' };
    if (player.seatIndex === null) return { ok: false, error: '当前已在观战席' };

    const isInActiveHand =
      this.street !== 'waiting' &&
      this.street !== 'showdown' &&
      (player.status === 'active' || player.status === 'allin');

    if (isInActiveHand && player.status === 'allin') {
      return { ok: false, error: '已全下的玩家需等待本局结算后离座' };
    }

    if (isInActiveHand && player.status === 'active') {
      if (this.actingSeat === player.seatIndex) {
        this.handleAction(playerId, { type: 'fold' });
      } else {
        player.status = 'folded';
      }
    }

    this.seats[player.seatIndex] = null;
    player.seatIndex = null;
    player.cards = [];
    player.betThisStreet = 0;
    player.totalBetThisHand = 0;
    player.status = 'waiting_next_hand';
    this.addLog(`${player.name} 起身观战`);

    if (this.street !== 'waiting' && this.street !== 'showdown') {
      this.checkPostRemovalProgress();
    }

    this.onBroadcast();
    return { ok: true };
  }

  /** Mid-game chip buy-in / rebuy */
  public buyChips(playerId: string, amount: number): { ok: boolean; error?: string } {
    const player = this.playersById.get(playerId);
    if (!player) return { ok: false, error: '玩家不存在' };
    if (player.seatIndex === null) {
      return { ok: false, error: '请先选择空座位入座' };
    }

    const cleanAmount = Math.floor(amount);
    if (!Number.isFinite(cleanAmount) || cleanAmount < this.config.bigBlind) {
      return { ok: false, error: `单次购买筹码不能少于大盲注 (${this.config.bigBlind})` };
    }
    if (cleanAmount > 10_000_000) {
      return { ok: false, error: '单次购买筹码过多' };
    }

    const canCreditImmediately =
      this.street === 'waiting' ||
      this.street === 'showdown' ||
      player.status === 'waiting_next_hand' ||
      player.status === 'busted';

    player.totalBuyIn += cleanAmount;

    if (canCreditImmediately) {
      player.chips += cleanAmount;
      if (player.status === 'busted') {
        player.status = 'waiting_next_hand';
      }
      this.addLog(`${player.name} 购买了 ${cleanAmount} 筹码（已到账）`, 'gold');
    } else {
      player.pendingRebuy += cleanAmount;
      this.addLog(`${player.name} 预约购买 ${cleanAmount} 筹码（下局生效）`, 'gold');
    }

    this.onBroadcast();
    return { ok: true };
  }

  public setCharacter(playerId: string, characterId: number): { ok: boolean; error?: string } {
    const p = this.playersById.get(playerId);
    if (!p) return { ok: false, error: '玩家不存在' };
    p.characterId = clampCharacter(characterId);
    this.onBroadcast();
    return { ok: true };
  }

  public startGame(playerId: string): { ok: boolean; error?: string } {
    if (playerId !== this.hostId) {
      return { ok: false, error: '只有房主可以开始游戏' };
    }
    if (this.street !== 'waiting' && this.street !== 'showdown') {
      return { ok: false, error: '牌局正在进行中' };
    }
    const ok = this.startNextHand();
    if (!ok) {
      return { ok: false, error: '至少需要 2 名持有筹码的入座玩家才能开局' };
    }
    return { ok: true };
  }

  public showCards(playerId: string): { ok: boolean; error?: string } {
    const player = this.playersById.get(playerId);
    if (!player) return { ok: false, error: '玩家不存在' };
    if (this.street !== 'showdown') return { ok: false, error: '仅在结算阶段可亮牌' };
    if (player.cards.length !== 2) return { ok: false, error: '当前没有可亮出的底牌' };
    player.hasShownCards = true;
    this.addLog(`${player.name} 主动亮出了底牌`, 'gold');
    this.onBroadcast();
    return { ok: true };
  }

  public startNextHand(): boolean {
    this.clearTimers();
    this.isRunoutInProgress = false;
    this.revealedAll = false;
    this.showdownResults = null;
    this.nextHandAt = null;
    this.handWinnerIds.clear();
    this.pausedForNoHumans = false;
    this.communityCards = [];
    this.actedPlayerIds.clear();
    this.fullRaiseLockoutIds.clear();
    this.currentHighestBet = 0;
    this.minRaiseIncrement = this.config.bigBlind;

    // Apply pending rebuys and reset per-hand fields
    for (const seat of this.seats) {
      if (!seat) continue;
      if (seat.pendingRebuy > 0) {
        seat.chips += seat.pendingRebuy;
        seat.pendingRebuy = 0;
      }
      seat.betThisStreet = 0;
      seat.totalBetThisHand = 0;
      seat.cards = [];
      seat.lastAction = undefined;
      seat.hasShownCards = false;
      if (seat.bot) {
        // How the last hand went colours how it plays the next one
        const event = updateBotMood(seat.bot, seat.chips, this.config.bigBlind);
        if (event) {
          const lines = MOOD_LINES[event];
          this.addLog(`${seat.name} ${lines[Math.floor(Math.random() * lines.length)]}`, event === 'tilted' ? 'danger' : 'normal');
        }
        if (seat.chips <= 0) {
          seat.chips = this.config.initialChips;
          seat.totalBuyIn += this.config.initialChips;
          this.addLog(`${seat.name} 补充了 ${this.config.initialChips} 筹码`, 'gold');
        }
        markBotHandStart(seat.bot, seat.chips);
      }
      seat.status = seat.chips > 0 ? 'waiting_next_hand' : 'busted';
    }

    const eligibleSeats = this.getEligibleSeatIndices();
    if (eligibleSeats.length < 2) {
      this.street = 'waiting';
      this.actingSeat = null;
      this.sbSeat = null;
      this.bbSeat = null;
      this.addLog('持有筹码的入座玩家不足 2 人，等待玩家入座或购买筹码');
      this.onBroadcast();
      return false;
    }

    this.handNumber += 1;

    // Rotate dealer clockwise
    if (this.dealerSeat === null) {
      this.dealerSeat = eligibleSeats[0];
    } else {
      this.dealerSeat = this.findNextInList(eligibleSeats, this.dealerSeat);
    }

    if (eligibleSeats.length === 2) {
      this.sbSeat = this.dealerSeat;
      this.bbSeat = this.findNextInList(eligibleSeats, this.dealerSeat);
    } else {
      this.sbSeat = this.findNextInList(eligibleSeats, this.dealerSeat);
      this.bbSeat = this.findNextInList(eligibleSeats, this.sbSeat);
    }

    // Shuffle and deal hole cards
    this.deck = shuffleDeck(createDeck(), this.randomInt);
    for (const sIdx of eligibleSeats) {
      const p = this.seats[sIdx]!;
      p.status = 'active';
      p.cards = [this.deck.pop()!, this.deck.pop()!];
    }

    // Collect Ante (dead money into totalBetThisHand, does not affect betThisStreet)
    if (this.config.ante > 0) {
      for (const sIdx of eligibleSeats) {
        const p = this.seats[sIdx]!;
        const antePaid = Math.min(p.chips, this.config.ante);
        p.chips -= antePaid;
        p.totalBetThisHand += antePaid;
        if (p.chips === 0) {
          p.status = 'allin';
        }
      }
    }

    // Collect Small Blind & Big Blind
    const sbPlayer = this.seats[this.sbSeat]!;
    const bbPlayer = this.seats[this.bbSeat]!;

    const sbPosted = Math.min(sbPlayer.chips, this.config.smallBlind);
    sbPlayer.chips -= sbPosted;
    sbPlayer.betThisStreet += sbPosted;
    sbPlayer.totalBetThisHand += sbPosted;
    sbPlayer.lastAction = { type: 'sb', amount: sbPosted, handId: this.handNumber };
    if (sbPlayer.chips === 0) sbPlayer.status = 'allin';

    const bbPosted = Math.min(bbPlayer.chips, this.config.bigBlind);
    bbPlayer.chips -= bbPosted;
    bbPlayer.betThisStreet += bbPosted;
    bbPlayer.totalBetThisHand += bbPosted;
    bbPlayer.lastAction = { type: 'bb', amount: bbPosted, handId: this.handNumber };
    if (bbPlayer.chips === 0) bbPlayer.status = 'allin';

    this.currentHighestBet = Math.max(sbPosted, bbPosted);
    this.minRaiseIncrement = this.config.bigBlind;
    this.street = 'preflop';

    this.addLog(`第 ${this.handNumber} 手牌开始`, 'gold');

    // Preflop first actor: in Heads-Up SB (=Dealer) acts first; in 3+ players UTG (after BB) acts first
    const firstFrom = eligibleSeats.length === 2 ? this.dealerSeat - 1 : this.bbSeat;
    const nextSeat = this.findNextActingSeat(firstFrom);

    if (nextSeat === null) {
      this.beginAllInRunout();
      return true;
    }

    this.setActingSeat(nextSeat);
    this.onBroadcast();
    return true;
  }

  public handleAction(
    playerId: string,
    payload: PlayerActionPayload,
  ): { ok: boolean; error?: string } {
    if (this.street === 'waiting' || this.street === 'showdown' || this.isRunoutInProgress) {
      return { ok: false, error: '当前阶段无法操作' };
    }
    if (this.actingSeat === null) {
      return { ok: false, error: '当前没有等待行动的座位' };
    }

    const player = this.playersById.get(playerId);
    if (!player || player.seatIndex !== this.actingSeat) {
      return { ok: false, error: '尚未轮到您行动' };
    }
    if (player.status !== 'active') {
      return { ok: false, error: '当前状态无法行动' };
    }

    const toCall = Math.max(0, this.currentHighestBet - player.betThisStreet);
    const maxTotalThisStreet = player.betThisStreet + player.chips;
    const minRaiseTo = this.currentHighestBet + this.minRaiseIncrement;

    switch (payload.type) {
      case 'fold': {
        player.status = 'folded';
        player.lastAction = { type: 'fold', handId: this.handNumber };
        this.actedPlayerIds.add(player.id);
        this.addLog(`${player.name} 弃牌`);
        break;
      }

      case 'check': {
        if (toCall > 0) {
          return { ok: false, error: `需跟注 ${toCall} 才能继续，无法过牌` };
        }
        player.lastAction = { type: 'check', handId: this.handNumber };
        this.actedPlayerIds.add(player.id);
        this.addLog(`${player.name} 过牌`);
        break;
      }

      case 'call': {
        if (toCall <= 0) {
          return { ok: false, error: '当前无需跟注，请选择过牌或加注' };
        }
        const paid = Math.min(player.chips, toCall);
        player.chips -= paid;
        player.betThisStreet += paid;
        player.totalBetThisHand += paid;
        if (player.chips === 0) {
          player.status = 'allin';
          player.lastAction = { type: 'allin', amount: player.betThisStreet, handId: this.handNumber };
          this.addLog(`${player.name} 跟注全下 ${player.betThisStreet}`, 'danger');
        } else {
          player.lastAction = { type: 'call', amount: paid, handId: this.handNumber };
          this.addLog(`${player.name} 跟注 ${paid}`);
        }
        this.actedPlayerIds.add(player.id);
        break;
      }

      case 'raise': {
        if (this.fullRaiseLockoutIds.has(player.id)) {
          return { ok: false, error: '当前仅可跟注或弃牌，不可再加注' };
        }
        const requested = Math.floor(payload.raiseTo ?? 0);
        if (!Number.isFinite(requested)) {
          return { ok: false, error: '无效的加注金额' };
        }
        if (requested <= this.currentHighestBet) {
          return { ok: false, error: '加注总额必须高于当前最高下注' };
        }
        if (requested > maxTotalThisStreet) {
          return { ok: false, error: '筹码不足' };
        }
        // Must meet minRaiseTo unless going all-in with entire stack
        if (requested < minRaiseTo && requested < maxTotalThisStreet) {
          return { ok: false, error: `最小加注至 ${minRaiseTo}` };
        }

        const added = requested - player.betThisStreet;
        const raiseDelta = requested - this.currentHighestBet;
        const isFullRaise = raiseDelta >= this.minRaiseIncrement;

        player.chips -= added;
        player.betThisStreet = requested;
        player.totalBetThisHand += added;

        if (isFullRaise) {
          this.minRaiseIncrement = raiseDelta;
          this.currentHighestBet = requested;
          this.actedPlayerIds.clear();
          this.fullRaiseLockoutIds.clear();
          this.actedPlayerIds.add(player.id);
        } else {
          // Short all-in raise: updates highest bet, locks out already-acted players from re-raising
          this.currentHighestBet = requested;
          for (const actedId of this.actedPlayerIds) {
            if (actedId !== player.id) {
              this.fullRaiseLockoutIds.add(actedId);
            }
          }
          this.actedPlayerIds.add(player.id);
        }

        if (player.chips === 0) {
          player.status = 'allin';
          player.lastAction = { type: 'allin', amount: requested, handId: this.handNumber };
          this.addLog(`${player.name} 加注全下至 ${requested}`, 'danger');
        } else {
          player.lastAction = { type: 'raise', amount: requested, handId: this.handNumber };
          this.addLog(`${player.name} 加注至 ${requested}`, 'gold');
        }
        break;
      }

      case 'allin': {
        if (player.chips <= 0) {
          return { ok: false, error: '没有可用筹码' };
        }
        if (maxTotalThisStreet > this.currentHighestBet && this.fullRaiseLockoutIds.has(player.id)) {
          return { ok: false, error: '当前不可再加注，仅可跟注全下' };
        }
        const added = player.chips;
        const newTotal = maxTotalThisStreet;
        const isRaise = newTotal > this.currentHighestBet;

        player.chips = 0;
        player.betThisStreet = newTotal;
        player.totalBetThisHand += added;
        player.status = 'allin';
        player.lastAction = { type: 'allin', amount: newTotal, handId: this.handNumber };

        if (isRaise) {
          const raiseDelta = newTotal - this.currentHighestBet;
          const isFullRaise = raiseDelta >= this.minRaiseIncrement;
          this.currentHighestBet = newTotal;
          if (isFullRaise) {
            this.minRaiseIncrement = raiseDelta;
            this.actedPlayerIds.clear();
            this.fullRaiseLockoutIds.clear();
            this.actedPlayerIds.add(player.id);
          } else {
            for (const actedId of this.actedPlayerIds) {
              if (actedId !== player.id) {
                this.fullRaiseLockoutIds.add(actedId);
              }
            }
            this.actedPlayerIds.add(player.id);
          }
          this.addLog(`${player.name} 全下 ${newTotal}`, 'danger');
        } else {
          this.actedPlayerIds.add(player.id);
          this.addLog(`${player.name} 跟注全下 ${newTotal}`, 'danger');
        }
        break;
      }

      default:
        return { ok: false, error: '未知操作' };
    }

    this.advanceAfterAction(player.seatIndex!);
    this.onBroadcast();
    return { ok: true };
  }

  private checkPostRemovalProgress(): void {
    const contenders = this.getContenderPlayers();
    if (contenders.length <= 1) {
      this.resolveByFold();
      return;
    }
    if (this.actingSeat !== null && !this.seats[this.actingSeat]) {
      const next = this.findNextActingSeat(this.actingSeat);
      if (next !== null) {
        this.setActingSeat(next);
      } else {
        this.finishBettingRound();
      }
    }
  }

  private advanceAfterAction(lastSeat: number): void {
    const contenders = this.getContenderPlayers();
    if (contenders.length <= 1) {
      this.resolveByFold();
      return;
    }

    const nextSeat = this.findNextActingSeat(lastSeat);
    if (nextSeat !== null) {
      this.setActingSeat(nextSeat);
      return;
    }

    this.finishBettingRound();
  }

  private finishBettingRound(): void {
    this.clearTurnTimer();
    this.actingSeat = null;

    if (this.street === 'river') {
      this.resolveShowdown();
      return;
    }

    const activePlayers = this.getActivePlayers();
    if (activePlayers.length <= 1) {
      // Everyone else is all-in -> dramatic runout
      this.beginAllInRunout();
      return;
    }

    this.advanceStreetAndSetActor();
  }

  private advanceStreetAndSetActor(): void {
    for (const s of this.seats) {
      if (s) {
        s.betThisStreet = 0;
        if (s.lastAction && s.status === 'active') {
          s.lastAction = undefined;
        }
      }
    }
    this.currentHighestBet = 0;
    this.minRaiseIncrement = this.config.bigBlind;
    this.actedPlayerIds.clear();
    this.fullRaiseLockoutIds.clear();

    if (this.street === 'preflop') {
      this.street = 'flop';
      this.deck.pop(); // burn
      this.communityCards.push(this.deck.pop()!, this.deck.pop()!, this.deck.pop()!);
    } else if (this.street === 'flop') {
      this.street = 'turn';
      this.deck.pop(); // burn
      this.communityCards.push(this.deck.pop()!);
    } else if (this.street === 'turn') {
      this.street = 'river';
      this.deck.pop(); // burn
      this.communityCards.push(this.deck.pop()!);
    }

    const firstPostflop = this.findNextActingSeat(this.dealerSeat ?? -1);
    if (firstPostflop === null) {
      this.beginAllInRunout();
      return;
    }
    this.setActingSeat(firstPostflop);
  }

  private beginAllInRunout(): void {
    this.clearTurnTimer();
    this.actingSeat = null;
    this.isRunoutInProgress = true;
    this.revealedAll = true;
    this.returnUncalledBetIfAny();

    for (const s of this.seats) {
      if (s) s.betThisStreet = 0;
    }
    this.currentHighestBet = 0;
    this.onBroadcast();

    const step = () => {
      if (this.street === 'river') {
        this.isRunoutInProgress = false;
        this.resolveShowdown();
        this.onBroadcast();
        return;
      }

      if (this.street === 'preflop') {
        this.street = 'flop';
        this.deck.pop();
        this.communityCards.push(this.deck.pop()!, this.deck.pop()!, this.deck.pop()!);
      } else if (this.street === 'flop') {
        this.street = 'turn';
        this.deck.pop();
        this.communityCards.push(this.deck.pop()!);
      } else if (this.street === 'turn') {
        this.street = 'river';
        this.deck.pop();
        this.communityCards.push(this.deck.pop()!);
      }

      this.onBroadcast();
      this.runoutTimer = setTimeout(step, this.runoutStepMs);
    };

    if (this.street === 'river') {
      this.isRunoutInProgress = false;
      this.resolveShowdown();
      this.onBroadcast();
    } else {
      this.runoutTimer = setTimeout(step, this.runoutStepMs);
    }
  }

  /**
   * Returns any uncalled excess bet from the highest bettor before pots are calculated.
   * Ensures uncalled chips are never treated as won pot money.
   */
  private returnUncalledBetIfAny(): void {
    const contenders = this.getContenderPlayers();
    if (contenders.length === 0) return;

    const allInHand = this.getPlayersWithContribution();
    if (allInHand.length < 2) return;

    // Sort all contributors by totalBetThisHand desc
    const sorted = [...allInHand].sort((a, b) => b.totalBetThisHand - a.totalBetThisHand);
    const highest = sorted[0];
    const secondHighest = sorted[1];

    if (highest.totalBetThisHand > secondHighest.totalBetThisHand && highest.status !== 'folded') {
      const excess = highest.totalBetThisHand - secondHighest.totalBetThisHand;
      highest.totalBetThisHand -= excess;
      highest.chips += excess;
      if (highest.status === 'allin' && highest.chips > 0) {
        highest.status = 'active';
      }
    }
  }

  private resolveByFold(): void {
    this.clearTurnTimer();
    this.actingSeat = null;
    this.returnUncalledBetIfAny();

    const contenders = this.getContenderPlayers();
    const winner = contenders[0];
    const totalPot = this.getTotalPotAmount();

    for (const s of this.seats) {
      if (s) s.betThisStreet = 0;
    }
    this.currentHighestBet = 0;
    this.street = 'showdown';

    if (winner && totalPot > 0) {
      winner.chips += totalPot;
      this.handWinnerIds.add(winner.id);
      this.showdownResults = [
        {
          potLabel: '主池',
          potAmount: totalPot,
          winners: [
            {
              playerId: winner.id,
              playerName: winner.name,
              seatIndex: winner.seatIndex!,
              amount: totalPot,
            },
          ],
        },
      ];
      this.addLog(`${winner.name} 赢得底池 ${totalPot}`, 'win');
    } else {
      this.showdownResults = [];
    }

    // Uncontested pots need less ceremony than a real showdown
    this.scheduleNextHand(Math.round(this.nextHandDelayMs * 0.55));
  }

  private resolveShowdown(): void {
    this.clearTurnTimer();
    this.actingSeat = null;
    this.revealedAll = true;
    this.returnUncalledBetIfAny();

    for (const s of this.seats) {
      if (s) s.betThisStreet = 0;
    }
    this.currentHighestBet = 0;
    this.street = 'showdown';

    const pots = this.buildPots();
    const evalMap = new Map<string, EvaluatedHand>();
    for (const p of this.getContenderPlayers()) {
      if (p.cards.length === 2 && this.communityCards.length === 5) {
        evalMap.set(p.id, evaluateBestHand([...p.cards, ...this.communityCards]));
      }
    }

    const results: HandWinnerInfo[] = [];

    for (const pot of pots) {
      const eligiblePlayers = pot.eligiblePlayerIds
        .map((id) => this.playersById.get(id))
        .filter((p): p is InternalPlayer => Boolean(p && p.status !== 'folded'));

      if (eligiblePlayers.length === 0) continue;

      let bestScore = -1;
      let winners: InternalPlayer[] = [];

      for (const p of eligiblePlayers) {
        const evaluated = evalMap.get(p.id);
        const score = evaluated ? evaluated.score : 0;
        if (score > bestScore) {
          bestScore = score;
          winners = [p];
        } else if (score === bestScore) {
          winners.push(p);
        }
      }

      // Order winners clockwise starting left of dealer for odd chip distribution
      const orderedWinners = this.sortPlayersClockwiseFromDealer(winners);
      const baseShare = Math.floor(pot.amount / orderedWinners.length);
      const remainder = pot.amount % orderedWinners.length;

      const winnerEntries: WinnerEntry[] = orderedWinners.map((w, idx) => {
        const extra = idx < remainder ? 1 : 0;
        const won = baseShare + extra;
        w.chips += won;
        this.handWinnerIds.add(w.id);
        const hand = evalMap.get(w.id);
        return {
          playerId: w.id,
          playerName: w.name,
          seatIndex: w.seatIndex!,
          amount: won,
          hand,
          oddChip: extra > 0,
        };
      });

      results.push({
        potLabel: pot.label,
        potAmount: pot.amount,
        winners: winnerEntries,
      });

      const summary = winnerEntries
        .map((w) => `${w.playerName}(${w.hand?.detailName ?? ''}) +${w.amount}`)
        .join('、');
      this.addLog(`${pot.label} ${pot.amount}：${summary}`, 'win');
    }

    this.showdownResults = results;
    this.scheduleNextHand();
  }

  private scheduleNextHand(delayMs = this.nextHandDelayMs): void {
    if (this.nextHandTimer) {
      clearTimeout(this.nextHandTimer);
    }
    this.nextHandAt = Date.now() + delayMs;
    this.nextHandTimer = setTimeout(() => {
      this.nextHandTimer = null;
      if (!this.hasConnectedHuman()) {
        // Don't let bots grind hands for an empty room
        this.pausedForNoHumans = true;
        this.nextHandAt = null;
        this.onBroadcast();
        return;
      }
      this.startNextHand();
    }, delayMs);
  }

  private setActingSeat(seatIndex: number): void {
    this.clearTurnTimer();
    this.actingSeat = seatIndex;

    if (this.config.turnSeconds > 0) {
      const durationMs = this.config.turnSeconds * 1000;
      this.turnDurationMs = durationMs;
      this.turnDeadline = Date.now() + durationMs;
      const actingPlayer = this.seats[seatIndex];
      if (actingPlayer) {
        const expectedHand = this.handNumber;
        this.turnTimer = setTimeout(() => {
          if (
            this.handNumber === expectedHand &&
            this.actingSeat === seatIndex &&
            this.street !== 'waiting' &&
            this.street !== 'showdown'
          ) {
            const toCall = Math.max(0, this.currentHighestBet - actingPlayer.betThisStreet);
            this.addLog(`${actingPlayer.name} 思考超时，系统自动${toCall === 0 ? '过牌' : '弃牌'}`, 'danger');
            this.handleAction(actingPlayer.id, { type: toCall === 0 ? 'check' : 'fold' });
          }
        }, durationMs);
      }
    } else {
      this.turnDeadline = null;
      this.turnDurationMs = null;
    }

    const actor = this.seats[seatIndex];
    if (actor?.bot) this.scheduleBotAction(actor);
  }

  private scheduleBotAction(bot: InternalPlayer): void {
    const seatIndex = bot.seatIndex!;
    const expectedHand = this.handNumber;
    const newStreet = this.actedPlayerIds.size === 0 && this.street !== 'preflop';
    const toCall = Math.max(0, this.currentHighestBet - bot.betThisStreet);
    const pot = Math.max(this.getTotalPotAmount(), this.config.bigBlind);
    let delay = this.botThinkMs({ newStreet, tempo: bot.bot?.tempo ?? 1, pressure: toCall / pot });
    if (this.turnDurationMs) delay = Math.min(delay, Math.max(0, this.turnDurationMs - 800));
    this.botTimer = setTimeout(() => {
      this.botTimer = null;
      if (this.handNumber !== expectedHand || this.actingSeat !== seatIndex || this.seats[seatIndex] !== bot) return;
      this.runBotTurn(bot);
    }, delay);
  }

  private runBotTurn(bot: InternalPlayer): void {
    const toCall = Math.max(0, this.currentHighestBet - bot.betThisStreet);
    let payload: PlayerActionPayload;
    try {
      payload = decideBotAction({
        holeCards: bot.cards,
        board: this.communityCards,
        street: this.street,
        opponents: this.getContenderPlayers().length - 1,
        pot: this.getTotalPotAmount(),
        toCall,
        chips: bot.chips,
        betThisStreet: bot.betThisStreet,
        currentHighestBet: this.currentHighestBet,
        minRaiseTo: this.fullRaiseLockoutIds.has(bot.id)
          ? this.currentHighestBet
          : this.currentHighestBet + this.minRaiseIncrement,
        bigBlind: this.config.bigBlind,
        smallBlind: this.config.smallBlind,
        style: bot.bot!,
        inPosition: this.isLastToAct(bot),
      });
    } catch {
      payload = { type: toCall === 0 ? 'check' : 'fold' };
    }
    const res = this.handleAction(bot.id, payload);
    if (!res.ok) {
      // Never stall the table on an illegal bot move
      const fallback = this.handleAction(bot.id, { type: toCall === 0 ? 'check' : 'call' });
      if (!fallback.ok) this.handleAction(bot.id, { type: 'fold' });
    }
  }

  /** True when no player who can still bet acts after this one on the current street. */
  private isLastToAct(player: InternalPlayer): boolean {
    const dealer = this.dealerSeat ?? 0;
    const total = this.seats.length;
    const dist = (seat: number) => (((seat - dealer - 1) % total) + total) % total;
    const mine = dist(player.seatIndex!);
    return this.getActivePlayers().every((p) => p === player || dist(p.seatIndex!) < mine);
  }

  private clearTurnTimer(): void {
    this.clearBotTimer();
    if (this.turnTimer) {
      clearTimeout(this.turnTimer);
      this.turnTimer = null;
    }
    this.turnDeadline = null;
    this.turnDurationMs = null;
  }

  private getEligibleSeatIndices(): number[] {
    const indices: number[] = [];
    for (let i = 0; i < this.seats.length; i++) {
      const p = this.seats[i];
      if (p && p.chips > 0) {
        indices.push(i);
      }
    }
    return indices;
  }

  private getActivePlayers(): InternalPlayer[] {
    return this.seats.filter((p): p is InternalPlayer => p !== null && p.status === 'active');
  }

  private getContenderPlayers(): InternalPlayer[] {
    return this.seats.filter(
      (p): p is InternalPlayer =>
        p !== null && (p.status === 'active' || p.status === 'allin'),
    );
  }

  private getPlayersWithContribution(): InternalPlayer[] {
    return this.seats.filter(
      (p): p is InternalPlayer => p !== null && p.totalBetThisHand > 0,
    );
  }

  private getTotalPotAmount(): number {
    let sum = 0;
    for (const s of this.seats) {
      if (s) sum += s.totalBetThisHand;
    }
    return sum;
  }

  private buildPots(): PotView[] {
    const withContrib = this.getPlayersWithContribution();
    const totalAmount = withContrib.reduce((sum, p) => sum + p.totalBetThisHand, 0);
    if (totalAmount <= 0) return [];

    const contenders = this.getContenderPlayers();
    const hasAllInContender = contenders.some((p) => p.status === 'allin');

    // Only split into Main + Side Pots when at least one non-folded contender is All-In.
    // Otherwise unmatched bets during an open street belong to a single unified pot.
    if (!hasAllInContender) {
      return [
        {
          label: '主池',
          amount: totalAmount,
          eligiblePlayerIds: contenders.map((p) => p.id),
        },
      ];
    }

    const contributions = withContrib.map((p) => ({
      playerId: p.id,
      totalBet: p.totalBetThisHand,
      folded: p.status === 'folded',
    }));
    return calculatePots(contributions);
  }

  private findNextInList(sortedIndices: number[], currentSeat: number): number {
    for (const idx of sortedIndices) {
      if (idx > currentSeat) return idx;
    }
    return sortedIndices[0];
  }

  private findNextActingSeat(fromSeat: number): number | null {
    const activePlayers = this.getActivePlayers();
    if (activePlayers.length === 0) return null;

    const totalSeats = this.seats.length;
    for (let offset = 1; offset <= totalSeats; offset++) {
      const idx = (((fromSeat + offset) % totalSeats) + totalSeats) % totalSeats;
      const p = this.seats[idx];
      if (!p || p.status !== 'active') continue;

      const owesChips = p.betThisStreet < this.currentHighestBet;
      const unactedAndContest = !this.actedPlayerIds.has(p.id) && activePlayers.length >= 2;

      if (owesChips || unactedAndContest) {
        return idx;
      }
    }

    return null;
  }

  private sortPlayersClockwiseFromDealer(players: InternalPlayer[]): InternalPlayer[] {
    const dealer = this.dealerSeat ?? 0;
    const total = this.seats.length;
    return [...players].sort((a, b) => {
      const distA = (((a.seatIndex! - dealer - 1) % total) + total) % total;
      const distB = (((b.seatIndex! - dealer - 1) % total) + total) % total;
      return distA - distB;
    });
  }

  public getSnapshotFor(viewerId: string): RoomSnapshot {
    const viewer = this.playersById.get(viewerId);
    const pots = this.buildPots();
    const totalPot = pots.reduce((acc, p) => acc + p.amount, 0);

    const seatsView: Array<SeatPlayerView | null> = this.seats.map((p) => {
      if (!p) return null;
      const isSelf = p.id === viewerId;
      const isRevealed =
        isSelf ||
        (this.revealedAll && p.status !== 'folded' && p.cards.length === 2) ||
        p.hasShownCards;

      let evaluatedHand: EvaluatedHand | null = null;
      if (isRevealed && p.cards.length === 2) {
        if (this.communityCards.length >= 3) {
          evaluatedHand = evaluateBestHand([...p.cards, ...this.communityCards]);
        } else if (isSelf) {
          evaluatedHand = evaluateBestHand(p.cards);
        }
      }

      const canShowCards =
        isSelf &&
        this.street === 'showdown' &&
        !this.revealedAll &&
        !p.hasShownCards &&
        p.cards.length === 2 &&
        this.handWinnerIds.has(p.id);

      return {
        id: p.id,
        seatIndex: p.seatIndex!,
        name: p.name,
        avatarId: p.avatarId,
        characterId: p.characterId,
        chips: p.chips,
        totalBuyIn: p.totalBuyIn,
        pendingRebuy: p.pendingRebuy,
        betThisStreet: p.betThisStreet,
        totalBetThisHand: p.totalBetThisHand,
        status: p.status,
        connected: p.connected,
        isHost: p.id === this.hostId,
        hasCards: p.cards.length === 2 && p.status !== 'folded',
        cards: isRevealed && p.cards.length === 2 ? p.cards : null,
        lastAction: p.lastAction,
        evaluatedHand,
        canShowCards,
        hasShownCards: p.hasShownCards,
        isBot: Boolean(p.bot),
        bot: p.bot ? profileOf(p.bot) : undefined,
      };
    });

    const spectators: SpectatorView[] = [];
    for (const p of this.playersById.values()) {
      if (p.seatIndex === null) {
        spectators.push({
          id: p.id,
          name: p.name,
          avatarId: p.avatarId,
          characterId: p.characterId,
          connected: p.connected,
          isHost: p.id === this.hostId,
        });
      }
    }

    let myEvaluatedHand: EvaluatedHand | null = null;
    if (viewer && viewer.cards.length === 2 && viewer.status !== 'folded') {
      if (this.communityCards.length >= 3) {
        myEvaluatedHand = evaluateBestHand([...viewer.cards, ...this.communityCards]);
      } else {
        myEvaluatedHand = evaluateBestHand(viewer.cards);
      }
    }

    const canRaiseForViewer =
      viewer && !this.fullRaiseLockoutIds.has(viewer.id)
        ? this.currentHighestBet + this.minRaiseIncrement
        : this.currentHighestBet;

    return {
      roomCode: this.roomCode,
      handNumber: this.handNumber,
      street: this.street,
      config: this.config,
      hostId: this.hostId,
      dealerSeat: this.dealerSeat,
      sbSeat: this.sbSeat,
      bbSeat: this.bbSeat,
      actingSeat: this.actingSeat,
      turnDeadline: this.turnDeadline,
      turnDurationMs: this.turnDurationMs,
      communityCards: this.communityCards,
      pots,
      totalPot,
      currentHighestBet: this.currentHighestBet,
      minRaiseTo: canRaiseForViewer,
      minRaiseIncrement: this.minRaiseIncrement,
      seats: seatsView,
      spectators,
      myPlayerId: viewerId,
      mySeatIndex: viewer?.seatIndex ?? null,
      myEvaluatedHand,
      showdownResults: this.showdownResults,
      nextHandAt: this.nextHandAt,
      actionLog: this.actionLog,
    };
  }
}

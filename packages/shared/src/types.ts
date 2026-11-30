import type { BotLevel, BotProfile, BotStylePick } from './bots.js';

export type Suit = 'spades' | 'hearts' | 'diamonds' | 'clubs';

/** 2..10, 11=J, 12=Q, 13=K, 14=A */
export type Rank = 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 | 11 | 12 | 13 | 14;

export interface Card {
  suit: Suit;
  rank: Rank;
  /** Unique two-char code e.g. 'As', 'Td', '2c' */
  id: string;
}

export enum HandCategory {
  HighCard = 0,
  OnePair = 1,
  TwoPair = 2,
  ThreeOfAKind = 3,
  Straight = 4,
  Flush = 5,
  FullHouse = 6,
  FourOfAKind = 7,
  StraightFlush = 8,
  RoyalFlush = 9,
}

export interface EvaluatedHand {
  category: HandCategory;
  categoryName: string;
  detailName: string;
  /** Comparable integer score; higher beats lower */
  score: number;
  tiebreakers: number[];
  bestFiveIds: string[];
}

export type Street = 'waiting' | 'preflop' | 'flop' | 'turn' | 'river' | 'showdown';

export type PlayerStatus =
  | 'active'
  | 'folded'
  | 'allin'
  | 'waiting_next_hand'
  | 'busted';

export type PlayerActionType = 'fold' | 'check' | 'call' | 'raise' | 'allin';

export interface RoomConfig {
  maxPlayers: number; // 2..9
  initialChips: number;
  smallBlind: number;
  bigBlind: number;
  ante: number;
  /** Turn timer in seconds; 0 means unlimited */
  turnSeconds: number;
}

export interface SeatPlayerView {
  id: string;
  seatIndex: number;
  name: string;
  avatarId: number;
  /** Chosen fighter for cut-in performances (0..4) */
  characterId: number;
  chips: number;
  totalBuyIn: number;
  pendingRebuy: number;
  betThisStreet: number;
  totalBetThisHand: number;
  status: PlayerStatus;
  connected: boolean;
  isHost: boolean;
  hasCards: boolean;
  cards: Card[] | null;
  lastAction?: {
    type: PlayerActionType | 'sb' | 'bb' | 'ante';
    amount?: number;
    handId: number;
  };
  evaluatedHand?: EvaluatedHand | null;
  canShowCards?: boolean;
  hasShownCards?: boolean;
  /** Computer-controlled player */
  isBot?: boolean;
  /** Level and style, for bots only */
  bot?: BotProfile;
}

export interface PotView {
  amount: number;
  eligiblePlayerIds: string[];
  label: string;
}

export interface WinnerEntry {
  playerId: string;
  playerName: string;
  seatIndex: number;
  amount: number;
  hand?: EvaluatedHand;
  oddChip?: boolean;
}

export interface HandWinnerInfo {
  potLabel: string;
  potAmount: number;
  winners: WinnerEntry[];
}

export interface ActionLogEntry {
  id: string;
  text: string;
  timestamp: number;
  tone?: 'normal' | 'gold' | 'danger' | 'win';
}

export interface SpectatorView {
  id: string;
  name: string;
  avatarId: number;
  characterId: number;
  connected: boolean;
  isHost: boolean;
}

export interface RoomSnapshot {
  roomCode: string;
  handNumber: number;
  street: Street;
  config: RoomConfig;
  hostId: string;
  dealerSeat: number | null;
  sbSeat: number | null;
  bbSeat: number | null;
  actingSeat: number | null;
  turnDeadline: number | null;
  turnDurationMs: number | null;
  communityCards: Card[];
  pots: PotView[];
  totalPot: number;
  currentHighestBet: number;
  minRaiseTo: number;
  minRaiseIncrement: number;
  seats: Array<SeatPlayerView | null>;
  spectators: SpectatorView[];
  myPlayerId: string;
  mySeatIndex: number | null;
  myEvaluatedHand: EvaluatedHand | null;
  showdownResults: HandWinnerInfo[] | null;
  nextHandAt: number | null;
  actionLog: ActionLogEntry[];
}

export interface CreateRoomPayload {
  playerName: string;
  avatarId: number;
  characterId?: number;
  config: RoomConfig;
  /** Computer players to seat right away */
  bots?: number;
  /** Level / style for those bots */
  botLevel?: BotLevel;
  botStyle?: BotStylePick;
}

export interface JoinRoomPayload {
  roomCode: string;
  playerName: string;
  avatarId: number;
  characterId?: number;
  seatIndex?: number;
  buyInAmount?: number;
  reconnectToken?: string;
}

export interface ReconnectPayload {
  roomCode: string;
  reconnectToken: string;
}

export interface JoinRoomAck {
  ok: boolean;
  error?: string;
  roomCode?: string;
  playerId?: string;
  reconnectToken?: string;
  snapshot?: RoomSnapshot;
}

export interface ActionAck {
  ok: boolean;
  error?: string;
}

export interface SitDownPayload {
  seatIndex: number;
  buyInAmount?: number;
}

export interface AddBotPayload {
  /** Seat to fill; omitted = first empty seat */
  seatIndex?: number;
  level?: BotLevel;
  style?: BotStylePick;
}

export interface ConfigureBotPayload {
  playerId: string;
  level: BotLevel;
  style: BotStylePick;
}

export interface RemoveBotPayload {
  playerId: string;
}

export interface SetCharacterPayload {
  characterId: number;
}

export interface BuyChipsPayload {
  amount: number;
}

export interface PlayerActionPayload {
  type: PlayerActionType;
  /** Target total bet for the current street when raising */
  raiseTo?: number;
}

export interface ServerInfoResponse {
  port: number;
  urls: string[];
  primaryUrl: string;
}

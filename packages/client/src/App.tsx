import type {
  ActionAck,
  CreateRoomPayload,
  JoinRoomAck,
  PlayerActionPayload,
  RoomConfig,
  RoomSnapshot,
  ServerInfoResponse,
} from '@poker/shared';
import { AnimatePresence, motion } from 'motion/react';
import { useEffect, useRef, useState } from 'react';
import { LobbyView } from './components/LobbyView.js';
import { PokerTableView } from './components/table/PokerTableView.js';
import type { BotPick } from './utils/botPrefs.js';
import {
  type StoredSession,
  clearSession,
  getSocket,
  loadProfile,
  loadSession,
  saveProfile,
  saveSession,
} from './utils/socket.js';

/** Lobby requests fail fast instead of leaving the UI busy when the server is unreachable. */
function request(event: string, payload: unknown, cb: (res: JoinRoomAck) => void): void {
  getSocket()
    .timeout(8000)
    .emit(event, payload, (err: Error | null, res: JoinRoomAck) => {
      cb(err ? { ok: false, error: '连接超时' } : res);
    });
}

export function App() {
  const initialProfile = loadProfile();
  const initialUrlRoom =
    typeof window !== 'undefined'
      ? new URLSearchParams(window.location.search).get('room') ?? ''
      : '';

  const [snapshot, setSnapshot] = useState<RoomSnapshot | null>(null);
  const [serverInfo, setServerInfo] = useState<ServerInfoResponse | null>(null);
  const [recentSession, setRecentSession] = useState<StoredSession | null>(() => loadSession());
  const [errorMsg, setErrorMsg] = useState<string | null>(null);
  const [toastMsg, setToastMsg] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const inRoomRef = useRef(false);
  inRoomRef.current = Boolean(snapshot);

  const showToast = (msg: string) => {
    setToastMsg(msg);
    setTimeout(() => {
      setToastMsg((cur) => (cur === msg ? null : cur));
    }, 2800);
  };

  useEffect(() => {
    fetch('/api/server-info')
      .then((res) => res.json())
      .then((data: ServerInfoResponse) => setServerInfo(data))
      .catch(() => {});
  }, []);

  useEffect(() => {
    const socket = getSocket();

    const onRoomState = (next: RoomSnapshot) => {
      setSnapshot(next);
    };

    const onConnect = () => {
      const saved = loadSession();
      if (saved && inRoomRef.current) {
        socket.emit(
          'room:reconnect',
          { roomCode: saved.roomCode, reconnectToken: saved.reconnectToken },
          (res: JoinRoomAck) => {
            if (res.ok && res.snapshot) {
              setSnapshot(res.snapshot);
            }
          },
        );
      }
    };

    socket.on('room:state', onRoomState);
    socket.on('connect', onConnect);

    return () => {
      socket.off('room:state', onRoomState);
      socket.off('connect', onConnect);
    };
  }, []);

  const handleCreateRoom = (
    playerName: string,
    avatarId: number,
    characterId: number,
    config: RoomConfig,
    bots: number,
    botPick: BotPick,
  ) => {
    setBusy(true);
    setErrorMsg(null);
    saveProfile(playerName, avatarId, characterId);

    const payload: CreateRoomPayload = {
      playerName,
      avatarId,
      characterId,
      config,
      bots,
      botLevel: botPick.level,
      botStyle: botPick.style,
    };
    request('room:create', payload, (res) => {
      setBusy(false);
      if (!res.ok || !res.snapshot || !res.roomCode || !res.playerId || !res.reconnectToken) {
        setErrorMsg(res.error ?? '创建房间失败');
        return;
      }
      const sess: StoredSession = {
        roomCode: res.roomCode,
        playerId: res.playerId,
        reconnectToken: res.reconnectToken,
        playerName,
        avatarId,
      };
      saveSession(sess);
      setRecentSession(sess);
      setSnapshot(res.snapshot);
    });
  };

  const handleJoinRoom = (roomCode: string, playerName: string, avatarId: number, characterId: number) => {
    setBusy(true);
    setErrorMsg(null);
    saveProfile(playerName, avatarId, characterId);

    const saved = loadSession();
    const reconnectToken =
      saved && saved.roomCode === roomCode ? saved.reconnectToken : undefined;

    request(
      'room:join',
      { roomCode, playerName, avatarId, characterId, reconnectToken },
      (res) => {
        setBusy(false);
        if (!res.ok || !res.snapshot || !res.roomCode || !res.playerId || !res.reconnectToken) {
          setErrorMsg(res.error ?? '加入房间失败');
          return;
        }
        const sess: StoredSession = {
          roomCode: res.roomCode,
          playerId: res.playerId,
          reconnectToken: res.reconnectToken,
          playerName,
          avatarId,
        };
        saveSession(sess);
        setRecentSession(sess);
        setSnapshot(res.snapshot);
      },
    );
  };

  const handleResumeSession = (sess: StoredSession) => {
    setBusy(true);
    setErrorMsg(null);
    request(
      'room:reconnect',
      { roomCode: sess.roomCode, reconnectToken: sess.reconnectToken },
      (res) => {
        setBusy(false);
        if (!res.ok || !res.snapshot) {
          if (res.error !== '连接超时') {
            clearSession();
            setRecentSession(null);
          }
          setErrorMsg(res.error ?? '牌桌已关闭');
          return;
        }
        setSnapshot(res.snapshot);
      },
    );
  };

  const handleAction = (payload: PlayerActionPayload) => {
    getSocket().emit('game:action', payload, (res: ActionAck) => {
      if (!res.ok && res.error) showToast(res.error);
    });
  };

  const handleStartGame = () => {
    getSocket().emit('room:start', (res: ActionAck) => {
      if (!res.ok && res.error) showToast(res.error);
    });
  };

  const handleSitDown = (seatIndex: number, buyInAmount?: number) => {
    getSocket().emit('room:sit', { seatIndex, buyInAmount }, (res: ActionAck) => {
      if (!res.ok && res.error) showToast(res.error);
    });
  };

  const handleStandUp = () => {
    getSocket().emit('room:stand', (res: ActionAck) => {
      if (!res.ok && res.error) showToast(res.error);
    });
  };

  const handleBuyChips = (amount: number) => {
    getSocket().emit('room:buyChips', { amount }, (res: ActionAck) => {
      if (!res.ok && res.error) showToast(res.error);
      else showToast(`+${amount.toLocaleString('en-US')}`);
    });
  };

  const handleSetCharacter = (characterId: number) => {
    const prof = loadProfile();
    saveProfile(prof.playerName, prof.avatarId, characterId);
    getSocket().emit('room:setCharacter', { characterId }, (res: ActionAck) => {
      if (!res.ok && res.error) showToast(res.error);
    });
  };

  const handleAddBot = (seatIndex: number | undefined, pick: BotPick) => {
    getSocket().emit('room:addBot', { seatIndex, level: pick.level, style: pick.style }, (res: ActionAck) => {
      if (!res.ok && res.error) showToast(res.error);
    });
  };

  const handleConfigureBot = (playerId: string, pick: BotPick) => {
    getSocket().emit('room:configureBot', { playerId, level: pick.level, style: pick.style }, (res: ActionAck) => {
      if (!res.ok && res.error) showToast(res.error);
    });
  };

  const handleRemoveBot = (playerId: string) => {
    getSocket().emit('room:removeBot', { playerId }, (res: ActionAck) => {
      if (!res.ok && res.error) showToast(res.error);
    });
  };

  const handleShowCards = () => {
    getSocket().emit('room:showCards', (res: ActionAck) => {
      if (!res.ok && res.error) showToast(res.error);
    });
  };

  const handleLeaveRoom = () => {
    getSocket().emit('room:leave', () => {
      clearSession();
      setRecentSession(null);
      setSnapshot(null);
    });
  };

  return (
    <>
      <AnimatePresence>
        {toastMsg && (
          <motion.div
            key={toastMsg}
            initial={{ opacity: 0, y: -20, scale: 0.9 }}
            animate={{ opacity: 1, y: 0, scale: 1 }}
            exit={{ opacity: 0, y: -12 }}
            className="fixed left-1/2 z-[100] -translate-x-1/2 rounded-xl border-2 border-ink bg-[#1b1330] px-4 py-2 font-cn text-[15px] text-gold shadow-[4px_4px_0_#000]"
            style={{ top: 'calc(var(--safe-top) + 58px)' }}
          >
            {toastMsg}
          </motion.div>
        )}
      </AnimatePresence>

      {!snapshot ? (
        <LobbyView
          initialRoomCode={initialUrlRoom}
          initialName={initialProfile.playerName}
          initialAvatar={initialProfile.avatarId}
          initialCharacter={initialProfile.characterId}
          recentSession={recentSession}
          serverInfo={serverInfo}
          errorMsg={errorMsg}
          busy={busy}
          onCreateRoom={handleCreateRoom}
          onJoinRoom={handleJoinRoom}
          onResumeSession={handleResumeSession}
        />
      ) : (
        <PokerTableView
          snapshot={snapshot}
          serverInfo={serverInfo}
          onStartGame={handleStartGame}
          onAction={handleAction}
          onSitDown={handleSitDown}
          onStandUp={handleStandUp}
          onBuyChips={handleBuyChips}
          onShowCards={handleShowCards}
          onSetCharacter={handleSetCharacter}
          onLeaveRoom={handleLeaveRoom}
          onAddBot={handleAddBot}
          onRemoveBot={handleRemoveBot}
          onConfigureBot={handleConfigureBot}
        />
      )}
    </>
  );
}

export default App;

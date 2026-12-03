import { useEffect, useRef, useState } from 'react';
import { Trophy, MonitorPlay } from 'lucide-react';
import { supabase } from './lib/supabase';

type Finisher = {id: string; participant_name: string; score: number};
export default function AudienceControls({ranked, refresh, download}: {
  ranked: Finisher[]; refresh: () => Promise<void>; download: () => void;
}) {
  const stage = useRef<HTMLDialogElement>(null);
  const reset = useRef<HTMLDialogElement>(null);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState('');
  useEffect(() => {
    const timer = window.setInterval(() => {
      if (stage.current?.open) void refresh();
    }, 5000);
    return () => clearInterval(timer);
  }, [refresh]);
  async function clear() {
    if (!supabase || busy) return;
    setBusy(true);
    try {
      const {error} = await supabase.rpc('clear_quiz_results');
      if (error) throw error;
      await refresh();
      setMessage('Results cleared. The next audience can use the same link.');
    } catch {
      setMessage('Could not confirm the reset. Refresh the dashboard before trying again.');
    } finally {
      setBusy(false);
      reset.current?.close();
    }
  }
  return <>
    <button className="outline-btn" onClick={() => {
      stage.current?.showModal();
      stage.current?.requestFullscreen?.().catch(() => {});
    }}><MonitorPlay size={16}/> Present results</button>
    <button className="outline-btn" onClick={() => reset.current?.showModal()}>Clear results</button>
    {message && <small role="status">{message}</small>}
    <dialog ref={reset} className="reset-dialog">
      <h2>Clear this audience’s results?</h2>
      <p>This permanently deletes all participants, scores and answers, including games in progress. Your questions and quiz link stay ready for the next audience.</p>
      <button className="outline-btn" onClick={download}>Export CSV first</button>
      <button autoFocus className="outline-btn" disabled={busy} onClick={() => reset.current?.close()}>Cancel</button>
      <button className="outline-btn" disabled={busy} onClick={() => void clear()}>{busy?'Clearing…':'Delete all results'}</button>
    </dialog>
    <dialog ref={stage} className="live-stage" aria-label="Live quiz results">
      <button className="stage-close" onClick={() => stage.current?.close()}>Close presentation</button>
      <header><Trophy size={48}/><p>THE TEACHER’S CHALLENGE</p><h1>Live leaderboard</h1></header>
      {ranked.length ? <ol>{ranked.slice(0, 6).map((p,i) => <li key={p.id}>
        <span>#{ranked.findIndex(other => other.score === p.score)+1}</span>
        <strong>{p.participant_name}</strong><b>{ranked[i].score} XP</b>
      </li>)}</ol> : <p>Waiting for the first finisher…</p>}
      <footer>{ranked.length} finished · Updates live</footer>
    </dialog>
  </>;
}

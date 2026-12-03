create extension if not exists pgcrypto;

create table if not exists public.admin_users (
  user_id uuid primary key references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);
create table if not exists public.questions (
  id uuid primary key default gen_random_uuid(),
  prompt text not null check (length(prompt) between 8 and 500),
  options jsonb not null check (jsonb_typeof(options)='array' and jsonb_array_length(options)=4),
  correct_index smallint not null check (correct_index between 0 and 3),
  category text not null default 'AI basics',
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);
create table if not exists public.attempts (
  id uuid primary key default gen_random_uuid(),
  ticket uuid not null unique default gen_random_uuid(),
  participant_name text not null check (length(participant_name) between 2 and 80),
  phone text not null check (length(phone) between 7 and 24),
  score integer not null default 0 check(score between 0 and 1200),
  correct_count smallint not null default 0 check(correct_count between 0 and 12),
  started_at timestamptz not null default now(),
  question_started_at timestamptz not null default now(),
  completed_at timestamptz,
  created_at timestamptz not null default now()
);
create table if not exists public.attempt_questions (
  attempt_id uuid not null references public.attempts(id) on delete cascade,
  position smallint not null check(position between 0 and 11),
  question_id uuid not null references public.questions(id),
  prompt text not null,
  options jsonb not null,
  correct_index smallint not null check(correct_index between 0 and 3),
  answered_at timestamptz,
  selected_index smallint check(selected_index between 0 and 3),
  was_correct boolean,
  primary key(attempt_id,position), unique(attempt_id,question_id)
);
create or replace view public.question_catalog with (security_barrier=true) as
  select id,prompt,category,is_active,created_at from public.questions where is_active;
alter table public.admin_users enable row level security;
alter table public.questions enable row level security;
alter table public.attempts enable row level security;
alter table public.attempt_questions enable row level security;
create or replace function public.is_event_admin() returns boolean language sql stable security definer set search_path=public as $$ select exists(select 1 from public.admin_users where user_id=auth.uid()) $$;
revoke all on function public.is_event_admin() from public;
grant execute on function public.is_event_admin() to authenticated;
create policy "Admins read admin list" on public.admin_users for select to authenticated using (public.is_event_admin());
create policy "Public sees active question prompts" on public.questions for select to anon using(is_active);
create policy "Admins manage question bank" on public.questions for all to authenticated using(public.is_event_admin()) with check(public.is_event_admin());
create policy "Admins read attempts" on public.attempts for select to authenticated using(public.is_event_admin());
create policy "Admins read attempt answers" on public.attempt_questions for select to authenticated using(public.is_event_admin());
revoke all on public.attempts, public.attempt_questions, public.admin_users from anon, authenticated;
grant select on public.attempts, public.attempt_questions, public.admin_users to authenticated;
revoke select on public.questions from anon;
grant select on public.questions to authenticated;
grant select on public.question_catalog to anon, authenticated;
grant insert, update, delete on public.questions to authenticated;

create or replace function public.start_quiz(p_name text,p_phone text)
returns jsonb language plpgsql security definer set search_path=public,extensions as $$
declare a public.attempts; q record; opt jsonb; correct_text text; i smallint:=0; result jsonb:='[]'::jsonb;
begin
 if length(trim(p_name)) not between 2 and 80 or length(trim(p_phone)) not between 7 and 24 then raise exception 'Enter a valid name and phone number'; end if;
 if (select count(*) from public.questions where is_active)<12 then raise exception 'At least 12 active questions are required'; end if;
 insert into public.attempts(participant_name,phone) values(trim(p_name),trim(p_phone)) returning * into a;
 for q in select id,prompt,options,correct_index,category from public.questions where is_active order by gen_random_uuid() limit 12 loop
   -- The option array is shuffled on the server; the answer index never leaves the database.
   select value into correct_text from jsonb_array_elements_text(q.options) with ordinality x(value,ord) where ord=q.correct_index+1;
   select jsonb_agg(value order by random()) into opt from jsonb_array_elements_text(q.options);
   insert into public.attempt_questions(attempt_id,position,question_id,prompt,options,correct_index)
   values(a.id,i,q.id,q.prompt,opt,(select ord-1 from jsonb_array_elements_text(opt) with ordinality x(value,ord) where value=correct_text limit 1));
   result:=result||jsonb_build_array(jsonb_build_object('id',q.id,'prompt',q.prompt,'options',opt,'category',q.category)); i:=i+1;
 end loop;
 return jsonb_build_object('ticket',a.ticket,'questions',result);
end $$;

create or replace function public.submit_quiz_answer(p_ticket uuid,p_position smallint,p_question_id uuid,p_selected smallint)
returns jsonb language plpgsql security definer set search_path=public,extensions as $$
declare a public.attempts; aq public.attempt_questions; ok boolean; answer_log jsonb;
begin
 select * into a from public.attempts where ticket=p_ticket for update;
 if not found then raise exception 'This quiz was not found'; end if;
 if p_position<0 or p_position>11 then raise exception 'Invalid question'; end if;
 select * into aq from public.attempt_questions where attempt_id=a.id and position=p_position for update;
 if not found or aq.question_id<>p_question_id then raise exception 'Question does not match this attempt'; end if;
 if aq.answered_at is not null then
   select coalesce(jsonb_agg(jsonb_build_object('position',position,'correct',was_correct) order by position),'[]'::jsonb) into answer_log from public.attempt_questions where attempt_id=a.id and answered_at is not null;
   return jsonb_build_object('correct',aq.was_correct,'score',a.score,'correctCount',a.correct_count,'completed',a.completed_at is not null,'answers',answer_log);
 end if;
 if a.completed_at is not null then raise exception 'This quiz has ended'; end if;
 if p_position<>(select count(*) from public.attempt_questions where attempt_id=a.id and answered_at is not null) then raise exception 'Questions must be answered in order'; end if;
 -- Requests after 15 seconds count as a timeout, regardless of the client timer.
 ok:=p_selected is not null and p_selected between 0 and 3 and now()<=a.question_started_at+interval '15 seconds' and p_selected=aq.correct_index;
 update public.attempt_questions set answered_at=now(),selected_index=p_selected,was_correct=ok where attempt_id=a.id and position=p_position;
 update public.attempts set score=score+case when ok then 100 else 0 end,correct_count=correct_count+case when ok then 1 else 0 end,
   question_started_at=now(),completed_at=case when p_position=11 then now() else null end where id=a.id returning * into a;
 select coalesce(jsonb_agg(jsonb_build_object('position',position,'correct',was_correct) order by position),'[]'::jsonb) into answer_log from public.attempt_questions where attempt_id=a.id and answered_at is not null;
 return jsonb_build_object('correct',ok,'score',a.score,'correctCount',a.correct_count,'completed',a.completed_at is not null,'answers',answer_log);
end $$;
revoke all on function public.start_quiz(text,text) from public,anon,authenticated;
revoke all on function public.submit_quiz_answer(uuid,smallint,uuid,smallint) from public,anon,authenticated;
grant execute on function public.start_quiz(text,text) to service_role;
grant execute on function public.submit_quiz_answer(uuid,smallint,uuid,smallint) to service_role;
do $$ begin alter publication supabase_realtime add table public.attempts; exception when duplicate_object then null; when undefined_object then null; end $$;

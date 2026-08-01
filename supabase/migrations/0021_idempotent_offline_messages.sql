begin;

alter table public.messages
  add column if not exists client_message_id uuid;

create unique index if not exists messages_sender_client_id_unique
on public.messages(sender_id, client_message_id)
where client_message_id is not null;

create or replace function public.send_conversation_message_v2(
  target_conversation_id uuid,
  target_client_message_id uuid,
  message_body text
)
returns public.messages
language plpgsql
security definer
set search_path = public
as $$
declare result_message public.messages%rowtype;
begin
  if auth.uid() is null then raise exception 'authentication_required'; end if;
  if target_client_message_id is null then raise exception 'client_message_id_required'; end if;
  if length(trim(message_body)) = 0 or length(message_body) > 2000 then
    raise exception 'invalid_message_body';
  end if;
  if not exists (
    select 1 from public.conversation_members member
    where member.conversation_id = target_conversation_id
      and member.user_id = auth.uid()
      and member.left_at is null and member.hidden_at is null
  ) then raise exception 'conversation_membership_required'; end if;
  if exists (
    select 1 from public.conversation_members member
    join public.user_blocks block on (
      (block.blocker_id = auth.uid() and block.blocked_id = member.user_id)
      or (block.blocker_id = member.user_id and block.blocked_id = auth.uid())
    )
    where member.conversation_id = target_conversation_id
      and member.user_id <> auth.uid()
  ) then raise exception 'message_blocked'; end if;

  insert into public.messages(
    conversation_id, sender_id, body, client_message_id
  ) values (
    target_conversation_id, auth.uid(), trim(message_body), target_client_message_id
  )
  on conflict (sender_id, client_message_id)
    where client_message_id is not null
  do update set body = public.messages.body
  returning * into result_message;
  return result_message;
end;
$$;

revoke all on function public.send_conversation_message_v2(uuid,uuid,text) from public;
grant execute on function public.send_conversation_message_v2(uuid,uuid,text) to authenticated;

commit;

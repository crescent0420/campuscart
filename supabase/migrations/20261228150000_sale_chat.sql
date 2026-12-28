-- CampusCart step 5: the two people in a sale can always open their chat.
-- Before this, a buyer who made an offer without chatting first could not
-- arrange the handover, because chats only opened on items still on sale.

create function public.open_sale_conversation(sale_id uuid)
returns uuid
language plpgsql security definer set search_path = ''
as $$
declare
  me uuid := private.require_member();
  deal public.sales;
  chat uuid;
begin
  select * into deal from public.sales s
  where s.id = open_sale_conversation.sale_id and me in (s.seller_id, s.buyer_id);
  if not found then
    perform private.fail('SALE_NOT_FOUND', 'This sale is not yours or does not exist.');
  end if;

  insert into public.conversations as c (listing_id, seller_id, buyer_id)
  values (deal.listing_id, deal.seller_id, deal.buyer_id)
  on conflict on constraint conversations_listing_id_buyer_id_key do update set updated_at = now()
  returning c.id into chat;
  return chat;
end;
$$;

grant execute on function public.open_sale_conversation(uuid) to authenticated;

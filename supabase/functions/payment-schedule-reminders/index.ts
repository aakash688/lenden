import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  const authHeader = req.headers.get("Authorization");
  const token = authHeader?.startsWith("Bearer ") ? authHeader.slice(7).trim() : "";

  const supabase = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  );

  const { data: authRow, error: authErr } = await supabase
    .from("_edge_cron_auth")
    .select("secret")
    .eq("id", 1)
    .maybeSingle();

  if (authErr || !authRow?.secret || authRow.secret !== token) {
    return new Response(JSON.stringify({ error: "Unauthorized" }), {
      status: 401,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }

  const todayStr = new Date().toISOString().slice(0, 10);

  const { data: schedules, error: fetchErr } = await supabase
    .from("payment_schedules")
    .select(
      "id, vendor_id, buyer_id, invoice_id, scheduled_date, amount, status, last_reminder_sent_at, invoice:invoice_id(id, total_amount, paid_amount, status)",
    )
    .neq("status", "completed");

  if (fetchErr) {
    return new Response(JSON.stringify({ error: fetchErr.message }), {
      status: 500,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }

  let sent = 0;
  let skipped = 0;

  for (const row of schedules ?? []) {
    const st = row.status as string;
    if (st === "completed") continue;

    const inv = row.invoice as { total_amount?: number; paid_amount?: number } | null;
    if (inv) {
      const total = Number(inv.total_amount ?? 0);
      const paid = Number(inv.paid_amount ?? 0);
      if (total - paid <= 0.01) {
        await supabase.from("payment_schedules").update({ status: "completed" }).eq("id", row.id);
        continue;
      }
    }

    const scheduledDate = row.scheduled_date as string;
    const sd = new Date(`${scheduledDate}T12:00:00.000Z`);
    const reminderStart = new Date(sd);
    reminderStart.setUTCDate(reminderStart.getUTCDate() - 1);
    const reminderStartStr = reminderStart.toISOString().slice(0, 10);

    if (todayStr < reminderStartStr) {
      skipped++;
      continue;
    }

    const last = row.last_reminder_sent_at as string | null;
    if (last === todayStr) {
      skipped++;
      continue;
    }

    const vendorId = row.vendor_id as string;
    const buyerId = row.buyer_id as string;

    const chatId = await getOrCreateChat(supabase, vendorId, buyerId);
    if (!chatId) {
      skipped++;
      continue;
    }

    const amt = row.amount as number | null;
    const body =
      `LenDen: Payment reminder — scheduled ${scheduledDate}. ` +
      (amt != null ? `Amount: ₹${Number(amt).toFixed(2)}. ` : "") +
      "Please pay or contact your vendor.";

    const messageId = crypto.randomUUID();
    const nowIso = new Date().toISOString();

    const { error: insErr } = await supabase.from("chat_messages").insert({
      id: messageId,
      chat_id: chatId,
      sender_id: vendorId,
      message_type: "system",
      content: body,
      is_read: false,
      message_status: "sent",
      created_at: nowIso,
      metadata: {
        kind: "scheduled_payment_reminder",
        payment_schedule_id: row.id,
        system: true,
      },
    });

    if (insErr) {
      console.error(insErr);
      skipped++;
      continue;
    }

    await supabase
      .from("chats")
      .update({
        last_message: body,
        last_message_at: nowIso,
        last_activity_type: "system",
      })
      .eq("id", chatId);

    await supabase
      .from("payment_schedules")
      .update({ last_reminder_sent_at: todayStr })
      .eq("id", row.id);

    sent++;
  }

  return new Response(
    JSON.stringify({
      ok: true,
      sent,
      skipped,
      scanned: schedules?.length ?? 0,
      date: todayStr,
    }),
    { headers: { ...corsHeaders, "Content-Type": "application/json" } },
  );
});

async function getOrCreateChat(
  supabase: ReturnType<typeof createClient>,
  vendorId: string,
  buyerId: string,
): Promise<string | null> {
  const { data: a } = await supabase
    .from("chats")
    .select("id")
    .eq("user_id", vendorId)
    .eq("contact_id", buyerId)
    .maybeSingle();
  if (a?.id) return a.id as string;
  const { data: b } = await supabase
    .from("chats")
    .select("id")
    .eq("user_id", buyerId)
    .eq("contact_id", vendorId)
    .maybeSingle();
  if (b?.id) return b.id as string;
  const id = crypto.randomUUID();
  const { error } = await supabase.from("chats").insert({
    id,
    user_id: vendorId,
    contact_id: buyerId,
    created_at: new Date().toISOString(),
    last_message_at: new Date().toISOString(),
  });
  if (error) {
    console.error(error);
    return null;
  }
  return id;
}

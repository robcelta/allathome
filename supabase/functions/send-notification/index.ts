import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { Resend } from "npm:resend";

const supabaseAdmin = createClient(
	Deno.env.get("SUPABASE_URL")!,
	Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
);
const resend = new Resend(Deno.env.get("RESEND_API_KEY")!);
const appUrl = (Deno.env.get("APP_URL") ?? "https://www.allathome.app").replace(/\/+$/, "");
const MAX_ATTEMPTS = 5;

type Row = Record<string, unknown>;

const text = (value: unknown): string => typeof value === "string" ? value.trim() : "";
const escapeHtml = (value: unknown): string => text(value)
	.replaceAll("&", "&amp;").replaceAll("<", "&lt;").replaceAll(">", "&gt;")
	.replaceAll('"', "&quot;").replaceAll("'", "&#39;");

function json(body: Row, status = 200): Response {
	return new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });
}

async function authorized(request: Request): Promise<boolean> {
	const candidate = request.headers.get("x-aah-webhook-secret");
	if (!candidate) return false;
	const { data, error } = await supabaseAdmin.rpc("verify_aah_provider_webhook_secret", { candidate_secret: candidate });
	return !error && data === true;
}

async function firstName(userId: string): Promise<string> {
	const { data } = await supabaseAdmin.from("profiles").select("full_name").eq("id", userId).maybeSingle();
	return text(data?.full_name).split(/\s+/)[0] ?? "";
}

async function publicName(userId: string): Promise<string> {
	const { data } = await supabaseAdmin.from("provider_listings").select("display_name").eq("user_id", userId).maybeSingle();
	return text(data?.display_name) || await firstName(userId);
}

function layout(title: string, body: string, ctaLabel: string, ctaPath: string): string {
	return `
		<div style="font-family:Arial,sans-serif;max-width:520px;margin:0 auto;color:#24354b">
			<h2 style="color:#137ccb">${escapeHtml(title)}</h2>
			${body}
			<p style="margin:24px 0"><a href="${appUrl}${ctaPath}" style="background:#137ccb;color:#fff;padding:12px 20px;border-radius:10px;text-decoration:none;font-weight:bold">${escapeHtml(ctaLabel)}</a></p>
			<p style="color:#8995a4;font-size:12px">Recibes este correo porque tienes una cuenta en All At Home.</p>
		</div>`;
}

function when(request: Row): string {
	const date = new Date(text(request.scheduled_at)).toLocaleDateString("es-AR", { day: "2-digit", month: "long", year: "numeric", timeZone: "America/Argentina/Buenos_Aires" });
	return `${date} · ${text(request.time_slot)}`;
}

async function buildEmail(event: string, payload: Row, recipientName: string): Promise<{ subject: string; html: string } | null> {
	const greeting = `<p>Hola${recipientName ? ` ${escapeHtml(recipientName)}` : ""},</p>`;

	if (event === "new_message") {
		const sender = await publicName(text(payload.sender_id));
		return {
			subject: "Tienes un mensaje nuevo en All At Home",
			html: layout("Tienes un mensaje nuevo", `${greeting}<p><strong>${escapeHtml(sender)}</strong> te escribió. Inicia sesión para leerlo y responder.</p>`, "Abrir mensajes", "/app/mensajes/"),
		};
	}

	const { data: request } = await supabaseAdmin.from("service_requests").select("*").eq("id", text(payload.request_id)).maybeSingle();
	if (!request) return null;
	const summary = `<p><strong>${escapeHtml(request.service_name)}</strong><br>${escapeHtml(when(request))}</p>`;
	const penalty = Number(payload.penalty_pct ?? 0);

	switch (event) {
		case "request_created": {
			const customer = await firstName(request.customer_id);
			return {
				subject: `Nueva solicitud: ${text(request.service_name)}`,
				html: layout("Tienes una solicitud nueva", `${greeting}<p>${escapeHtml(customer || "Un cliente")} te solicitó un servicio.</p>${summary}<p>Acéptala o recházala desde tu espacio profesional.</p>`, "Ver solicitud", "/app/solicitudes/"),
			};
		}
		case "request_accepted": {
			const provider = await publicName(request.provider_user_id);
			return {
				subject: "Tu solicitud fue aceptada",
				html: layout("¡Tu solicitud fue aceptada!", `${greeting}<p><strong>${escapeHtml(provider)}</strong> aceptó tu solicitud.</p>${summary}<p>Puedes escribirle para coordinar los detalles.</p>`, "Ver mi solicitud", "/app/solicitudes/"),
			};
		}
		case "request_rejected": {
			const provider = await publicName(request.provider_user_id);
			return {
				subject: "Tu solicitud no pudo ser aceptada",
				html: layout("Tu solicitud no fue aceptada", `${greeting}<p><strong>${escapeHtml(provider)}</strong> no puede atender esta solicitud.</p>${summary}<p>Puedes elegir a otro profesional en el catálogo.</p>`, "Explorar servicios", "/app/explorar/"),
			};
		}
		case "request_completed":
			return {
				subject: "Servicio completado: cuéntanos cómo te fue",
				html: layout("Tu servicio fue completado", `${greeting}${summary}<p>Tu reseña ayuda a otros clientes y al profesional.</p>`, "Dejar una reseña", "/app/solicitudes/"),
			};
		case "request_cancelled": {
			const byCustomer = payload.by === "customer";
			const penaltyText = penalty > 0 ? `<p>Se aplicó una penalidad del <strong>${penalty}%</strong> según la política de cancelación.</p>` : "";
			return {
				subject: "Una solicitud fue cancelada",
				html: layout("Solicitud cancelada", `${greeting}<p>${byCustomer ? "El cliente canceló" : "El profesional canceló"} esta solicitud.</p>${summary}${penaltyText}`, "Ver solicitudes", "/app/solicitudes/"),
			};
		}
		case "provider_no_show":
			return {
				subject: "Un cliente reportó que no te presentaste",
				html: layout("Reporte de ausencia", `${greeting}<p>Un cliente reportó que no te presentaste a este servicio.</p>${summary}${penalty > 0 ? `<p>Se aplicó una penalidad del <strong>${penalty}%</strong>.</p>` : ""}`, "Ver solicitudes", "/app/solicitudes/"),
			};
		default:
			return null;
	}
}

async function processRow(row: Row): Promise<boolean> {
	const id = text(row.id);
	try {
		const { data: userResult, error: userError } = await supabaseAdmin.auth.admin.getUserById(text(row.recipient_id));
		const email = userResult?.user?.email;
		if (userError || !email) throw new Error("Recipient has no email");
		const built = await buildEmail(text(row.event), (row.payload ?? {}) as Row, await firstName(text(row.recipient_id)));
		if (!built) {
			await supabaseAdmin.from("notification_outbox").update({ sent_at: new Date().toISOString(), last_error: "skipped: nothing to send" }).eq("id", id);
			return true;
		}
		const { error } = await resend.emails.send({
			from: "All At Home <notificaciones@allathome.app>",
			to: email,
			subject: built.subject,
			html: built.html,
		});
		if (error) throw new Error("Resend rejected the email");
		await supabaseAdmin.from("notification_outbox").update({ sent_at: new Date().toISOString(), last_error: null }).eq("id", id);
		return true;
	} catch (error) {
		const reason = error instanceof Error ? error.message : "unknown";
		await supabaseAdmin.from("notification_outbox")
			.update({ attempts: Number(row.attempts ?? 0) + 1, last_error: reason.slice(0, 200) }).eq("id", id);
		return false;
	}
}

Deno.serve(async (request) => {
	if (request.method !== "POST") return json({ ok: false, error: "Method not allowed" }, 405);
	if (!await authorized(request)) return json({ ok: false, error: "Unauthorized" }, 401);

	try {
		const payload = await request.json() as Row;
		let query = supabaseAdmin.from("notification_outbox").select("*")
			.is("sent_at", null).lt("attempts", MAX_ATTEMPTS).order("created_at").limit(20);
		// With an id: deliver that row. Without: sweep pending rows (retries).
		if (text(payload.id)) query = query.eq("id", text(payload.id));
		const { data: rows, error } = await query;
		if (error) throw error;

		let sent = 0;
		for (const row of rows ?? []) if (await processRow(row as Row)) sent += 1;
		return json({ ok: true, processed: rows?.length ?? 0, sent });
	} catch (error) {
		console.error("send-notification failed:", error instanceof Error ? error.name : "unknown");
		return json({ ok: false, error: "Processing failed" }, 500);
	}
});

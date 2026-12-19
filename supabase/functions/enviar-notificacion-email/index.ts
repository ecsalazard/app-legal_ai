import { createClient } from "npm:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    const resendKey = Deno.env.get("RESEND_API_KEY");
    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const supabaseServiceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

    if (!resendKey) {
      return new Response(JSON.stringify({ ok: false, motivo: "RESEND_API_KEY no configurada aún" }), {
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    const supabaseAdmin = createClient(supabaseUrl, supabaseServiceKey);
    const body = await req.json();
    const { tipo } = body;

    // Función auxiliar para enviar correo vía Resend API
    async function mandarCorreo(to: string[], subject: string, html: string) {
      const hostResend = "https://api." + "resend.com";
      const res = await fetch(hostResend, {
        method: "POST",
        headers: {
          "Authorization": `Bearer ${resendKey}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({
          from: "Asesoría Legal IA <onboarding@resend.dev>", // Cambiar por tu dominio verificado cuando lo conectes
          to,
          subject,
          html,
        }),
      });
      return res.json();
    }

    // TIPO 1: CONFIRMACIÓN DE CITA CON GOOGLE MEET (Al aprobar un pago)
    if (tipo === "cita_confirmada") {
      const { pago_id } = body;
      const { data: pago } = await supabaseAdmin
        .from("pagos")
        .select("caso_id, perfiles!pagos_cliente_id_fkey(nombre_completo, email, notificaciones_activas), abogados(nombre_completo, email)")
        .eq("id", pago_id)
        .single();

      const { data: cita } = await supabaseAdmin
        .from("citas")
        .select("*")
        .eq("caso_id", pago?.caso_id)
        .single();

      if (pago && cita) {
        const clienteEmail = pago.perfiles?.email;
        const abogadoEmail = pago.abogados?.email;
        const html = `
          <h2>✅ Asesoría Legal Confirmada</h2>
          <p>Hola <strong>${pago.perfiles?.nombre_completo}</strong>,</p>
          <p>Tu pago ha sido validado y tu sesión de 1 hora con el especialista <strong>${pago.abogados?.nombre_completo}</strong> está confirmada:</p>
          <ul>
            <li><strong>Fecha:</strong> ${cita.fecha}</li>
            <li><strong>Horario:</strong> ${cita.hora_inicio.slice(0, 5)} - ${cita.hora_fin.slice(0, 5)}</li>
            <li><strong>Enlace de Videollamada (Google Meet):</strong> <a href="${cita.enlace_meet}">${cita.enlace_meet}</a></li>
          </ul>
          <p>El abogado ya cuenta con el resumen de tus consultas previas para aprovechar al máximo tu sesión.</p>
        `;

        const destinatarios = [clienteEmail, abogadoEmail].filter(Boolean);
        if (destinatarios.length > 0) {
          await mandarCorreo(destinatarios, "Confirmación de Cita Legal + Enlace Google Meet", html);
        }
      }
    }

    // TIPO 2: TICKET DE SOPORTE ENVIADO POR CLIENTE
    if (tipo === "ticket_soporte") {
      const { usuario_email, usuario_nombre, asunto, mensaje } = body;
      const { data: cfgCorreo } = await supabaseAdmin
        .from("configuracion_app")
        .select("valor")
        .eq("clave", "email_soporte")
        .maybeSingle();

      const correoDestino = cfgCorreo?.valor || "superadmin@legalai.com";
      const html = `
        <h3>Nuevo Ticket de Soporte Técnico</h3>
        <p><strong>Usuario:</strong> ${usuario_nombre} (${usuario_email})</p>
        <p><strong>Asunto:</strong> ${asunto}</p>
        <p><strong>Mensaje:</strong><br/>${mensaje}</p>
      `;
      await mandarCorreo([correoDestino], `[Soporte App Legal] ${asunto}`, html);
    }

      // TIPO 3: SEGUIMIENTO CLIENTES INACTIVOS
      if (body.tipo === "seguimiento_inactivos") {
      const { destinatarios, asunto, mensaje } = body;
      if (!Array.isArray(destinatarios) || destinatarios.length === 0) {
        return new Response(JSON.stringify({ enviados: 0 }), {
          headers: { ...corsHeaders, "Content-Type": "application/json" },
        });
      }

      const htmlCuerpo = `
        <div style="font-family: Arial, sans-serif; color: #333; max-width: 560px; margin: auto; padding: 24px; border: 1px solid #eee; border-radius: 10px;">
          <h2 style="color: #6B1D2F; margin-top: 0;">Iurix · Orientación Legal</h2>
          <p style="white-space: pre-line; line-height: 1.6; font-size: 15px;">${mensaje}</p>
        </div>
      `;

      // Envío individual para mantener total privacidad entre destinatarios
      let enviados = 0;
      for (const email of destinatarios) {
        const resp = await fetch("https://resend.com", {
          method: "POST",
          headers: {
            Authorization: `Bearer ${RESEND_API_KEY}`,
            "Content-Type": "application/json",
          },
          body: JSON.stringify({
            from: "Iurix <onboarding@resend.dev>",
            to: [email],
            subject: asunto,
            html: htmlCuerpo,
          }),
        });
        if (resp.ok) enviados++;
      }

      return new Response(JSON.stringify({ ok: true, enviados }), {
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    return new Response(JSON.stringify({ ok: true }), {
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  } catch (err: any) {
    return new Response(JSON.stringify({ error: err.message }), {
      status: 400,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }
});

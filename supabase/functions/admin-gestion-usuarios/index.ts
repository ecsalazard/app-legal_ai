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
    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const supabaseServiceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
    const supabaseAdmin = createClient(supabaseUrl, supabaseServiceKey);

    const body = await req.json();
    const { accion } = body;

    // ACCIÓN 1: CREAR NUEVO USUARIO (ADMIN O ABOGADO) SIN CERRAR SESIÓN ACTUAL
    if (accion === "crear_usuario") {
      const { email, password, nombre_completo, telefono, rol } = body;

      if (!["admin", "abogado"].includes(rol)) {
        throw new Error("Rol no permitido.");
      }

      const { data: userData, error: authErr } = await supabaseAdmin.auth.admin.createUser({
        email: email.trim().toLowerCase(),
        password,
        email_confirm: true,
        user_metadata: { nombre_completo, telefono },
      });

      if (authErr) throw authErr;

      // Actualizar rol en perfiles y eliminar el caso gratis inicial (solo aplica a clientes)
      if (userData.user) {
        await supabaseAdmin
          .from("perfiles")
          .update({ rol, nombre_completo, telefono })
          .eq("id", userData.user.id);

        await supabaseAdmin
          .from("casos_legales")
          .delete()
          .eq("cliente_id", userData.user.id);
      }

      return new Response(JSON.stringify({ ok: true, user_id: userData.user?.id }), {
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    // ACCIÓN 2: ACTUALIZAR EMAIL EN AUTH + PERFILES + ABOGADOS
    if (accion === "actualizar_email") {
      const { user_id, nuevo_email } = body;
      const emailLimpio = nuevo_email.trim().toLowerCase();

      const { error: updErr } = await supabaseAdmin.auth.admin.updateUserById(user_id, {
        email: emailLimpio,
        email_confirm: true,
      });
      if (updErr) throw updErr;

      await supabaseAdmin.from("perfiles").update({ email: emailLimpio }).eq("id", user_id);
      await supabaseAdmin.from("abogados").update({ email: emailLimpio }).eq("usuario_id", user_id);

      return new Response(JSON.stringify({ ok: true }), {
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    throw new Error("Acción no reconocida.");
  } catch (err: any) {
    return new Response(JSON.stringify({ error: err.message }), {
      status: 400,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }
});

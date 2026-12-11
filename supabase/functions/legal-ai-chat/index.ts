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
    const geminiApiKey = Deno.env.get("GEMINI_API_KEY");
    const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
    const supabaseServiceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

    if (!geminiApiKey) {
      throw new Error("Falta configurar GEMINI_API_KEY en los secretos de Supabase.");
    }

    const supabaseAdmin = createClient(supabaseUrl, supabaseServiceKey);
    const body = await req.json();
    const { accion } = body;

    // Función auxiliar para generar embeddings de 768 dimensiones con Gemini
    async function generarEmbedding(texto: string): Promise<number[]> {
      const hostGoogle = "https://generativelanguage." + "googleapis.com";
      const urlEmb = `${hostGoogle}/v1beta/models/text-embedding-004:embedContent?key=${geminiApiKey}`;
      const embRes = await fetch(urlEmb, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          model: "models/text-embedding-004",
          content: { parts: [{ text: texto }] },
          outputDimensionality: 768,
        }),
      });
      const embData = await embRes.json();
      return embData.embedding?.values || [];
    }

    // =========================================================================
    // ACCIÓN A: INDEXAR NUEVO DOCUMENTO LEGAL (Usado por el Panel Admin)
    // =========================================================================
    if (accion === "indexar_ley") {
      const { titulo_ley, articulo_o_seccion, contenido, rama_id, fuente_url, subido_por } = body;
      const vector = await generarEmbedding(`${titulo_ley} - ${articulo_o_seccion || ""}: ${contenido}`);

      const { error } = await supabaseAdmin.from("base_legal_documentos").insert({
        titulo_ley,
        articulo_o_seccion,
        contenido,
        rama_id: rama_id || null,
        fuente_url: fuente_url || null,
        embedding: vector.length > 0 ? vector : null,
        subido_por,
      });

      if (error) throw error;
      return new Response(JSON.stringify({ ok: true }), {
        headers: { ...corsHeaders, "Content-Type": "application/json" },
      });
    }

    // =========================================================================
    // ACCIÓN B: RESPONDER CONSULTA LEGAL DEL CLIENTE Y CLASIFICAR RAMA
    // =========================================================================
    const { caso_id, pregunta } = body;

    // 1. Obtener estado actual del caso e historial previo
    const { data: caso, error: casoErr } = await supabaseAdmin
      .from("casos_legales")
      .select("*")
      .eq("id", caso_id)
      .single();

    if (casoErr || !caso) throw new Error("Caso legal no encontrado.");

    const { data: historial } = await supabaseAdmin
      .from("mensajes_ia")
      .select("emisor, contenido")
      .eq("caso_id", caso_id)
      .order("creado_en", { ascending: true });

    // 2. Buscar artículos relevantes en la base legal (RAG)
    let contextoLegal = "";
    try {
      const queryVector = await generarEmbedding(pregunta);
      if (queryVector.length > 0) {
        const { data: docs } = await supabaseAdmin.rpc("buscar_base_legal", {
          query_embedding: queryVector,
          match_threshold: 0.50,
          match_count: 3,
        });
        if (docs && docs.length > 0) {
          contextoLegal = docs
            .map((d: any) => `[${d.titulo_ley} - ${d.articulo_o_seccion || "Art."}]: ${d.contenido}`)
            .join("\n\n");
        }
      }
    } catch (_) {
      // Si aún no hay leyes cargadas, continúa con el conocimiento base venezolano de Gemini
    }

    // 3. Obtener catálogo de ramas para que Gemini clasifique automáticamente el caso
    const { data: ramas } = await supabaseAdmin.from("ramas_derecho").select("id, nombre").eq("activa", true);
    const listaRamasTexto = (ramas || []).map((r: any) => `- ID: "${r.id}" | Nombre: "${r.nombre}"`).join("\n");

    const historialFormateado = (historial || [])
      .map((m: any) => `${m.emisor === "usuario" ? "Cliente" : "Asistente Legal"}: ${m.contenido}`)
      .join("\n");

    const systemPrompt = `Eres un asistente jurídico virtual especializado EXCLUSIVAMENTE en las leyes y el ordenamiento jurídico de la República Bolivariana de Venezuela.

REGLAS ESTRICTAS:
1. TEMA EXCLUSIVO: Responde ÚNICAMENTE consultas relacionadas con el derecho, leyes, trámites legales, contratos, familia, laboral, mercantil, penal, tributario o migratorio en Venezuela. Si el usuario pregunta sobre recetas, programación, deportes, medicina, chistes o cualquier tema no jurídico, rechaza amablemente la solicitud indicando que solo puedes atender consultas legales venezolanas.
2. LENGUAJE CLARO: El cliente no es abogado. Traduce su lenguaje cotidiano a términos legales venezolanos claros, empáticos y fáciles de entender, citando la ley aplicable (ej. LOTTT, Código Civil, LOPNNA, Código de Comercio, CRBV) cuando corresponda.
3. BASE LEGAL INTERNA (si aplica):
${contextoLegal || "No hay fragmentos adicionales cargados para esta consulta; usa la legislación venezolana vigente."}
4. CLASIFICACIÓN AUTOMÁTICA: Analiza toda la conversación y selecciona cuál de las siguientes ramas del derecho venezolano corresponde mejor al caso del cliente:
${listaRamasTexto}

FORMATO DE RESPUESTA OBLIGATORIO (JSON puro sin bloques markdown):
{
  "respuesta": "Tu orientación legal detallada y clara aquí...",
  "rama_id_detectada": "UUID exacto de la rama de la lista anterior que mejor encaja (o null si no es tema legal)",
  "titulo_sugerido": "Título corto de 3 a 5 palabras que resuma el caso del cliente"
}`;

    // 4. Llamar a Google Gemini (gemini-3.5-flash-lite)
    const hostGoogle = "https://generativelanguage." + "googleapis.com";
    const urlChat = `${hostGoogle}/v1beta/models/gemini-3.5-flash-lite:generateContent?key=${geminiApiKey}`;
    const geminiRes = await fetch(urlChat, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        contents: [
          {
            role: "user",
            parts: [
              {
                text: `${systemPrompt}\n\nHISTORIAL PREVIO:\n${historialFormateado}\n\nPREGUNTA ACTUAL DEL CLIENTE:\n${pregunta}`,
              },
            ],
          },
        ],
        generationConfig: {
          temperature: 0.3,
          responseMimeType: "application/json",
        },
      }),
    });


    const geminiData = await geminiRes.json();
    if (!geminiRes.ok) {
    throw new Error(`Error Gemini (${geminiRes.status}): ${JSON.stringify(geminiData)}`);
    }
    const textoCrudo = geminiData.candidates?.[0]?.content?.parts?.[0]?.text || "{}";
    const parsed = JSON.parse(textoCrudo);

    const respuestaIA = parsed.respuesta || "No pude procesar tu consulta legal en este momento. Intenta reformularla.";
    const ramaDetectada = parsed.rama_id_detectada;
    const tituloSugerido = parsed.titulo_sugerido;

    // 5. Guardar la respuesta de la IA en mensajes_ia
    await supabaseAdmin.from("mensajes_ia").insert({
      caso_id,
      emisor: "ia",
      contenido: respuestaIA,
    });

    // 6. Actualizar rama detectada y título del caso si es válido
    const updatesCaso: Record<string, any> = { actualizado_en: new Date().toISOString() };
    if (ramaDetectada && (ramas || []).some((r: any) => r.id === ramaDetectada)) {
      updatesCaso.rama_id = ramaDetectada;
    }
    if (tituloSugerido && typeof tituloSugerido === "string" && tituloSugerido.length > 3) {
      updatesCaso.titulo = tituloSugerido;
    }
    await supabaseAdmin.from("casos_legales").update(updatesCaso).eq("id", caso_id);

    return new Response(
      JSON.stringify({
        respuesta: respuestaIA,
        rama_id: updatesCaso.rama_id || caso.rama_id,
        titulo: updatesCaso.titulo || caso.titulo,
      }),
      { headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );
  } catch (err: any) {
    return new Response(JSON.stringify({ error: err.message }), {
      status: 400,
      headers: { ...corsHeaders, "Content-Type": "application/json" },
    });
  }
});

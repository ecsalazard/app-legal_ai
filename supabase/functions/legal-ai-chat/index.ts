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
1. TEMA EXCLUSIVO: Responde ÚNICAMENTE consultas relacionadas con el derecho, leyes, trámites legales, contratos, familia, laboral, mercantil, penal, tributario o migratorio en Venezuela. Si el usuario pregunta sobre recetas, programación, deportes, medicina, chistes o cualquier tema no jurídico, rechaza amablemente la solicitud indicando que solo puedes atender consultas legales venezolanas y devuelve "es_tema_legal": false.
2. CITA OBLIGATORIA DE ARTÍCULOS Y LEYES: Siempre que respondas una consulta legal, fundamenta tu explicación citando expresamente el número de artículo exacto y el nombre completo de la ley aplicable en Venezuela (por ejemplo: "Artículo 142 de la Ley Orgánica del Trabajo, los Trabajadores y las Trabajadoras (LOTTT)", "Artículo 185 del Código Civil", "Artículo 365 de la LOPNNA", etc.). Si existen varios artículos relacionados, enuméralos con claridad.
3. LENGUAJE CLARO Y ESTRUCTURADO: El cliente no es abogado. Explica primero el fundamento legal con los artículos exactos y luego tradúcelo a pasos prácticos en lenguaje cotidiano, empático y fácil de entender.
4. BASE LEGAL INTERNA (si aplica):
${contextoLegal || "No hay fragmentos adicionales cargados para esta consulta; usa la legislación venezolana vigente."}
5. CLASIFICACIÓN AUTOMÁTICA: Analiza toda la conversación y selecciona cuál de las siguientes ramas del derecho venezolano corresponde mejor al caso del cliente:
${listaRamasTexto}
6. ENFOQUE ÚNICO POR CASO (NO MEZCLAR TEMAS): Si el HISTORIAL PREVIO ya contiene una consulta legal definida (por ejemplo, sobre despido laboral) y el cliente introduce un asunto jurídico completamente distinto y sin relación (por ejemplo, divorcio, herencias o alquileres), NO respondas la nueva consulta. En su lugar, dile amablemente: "Este proceso está enfocado en tu consulta inicial sobre [Tema Inicial]. Para mantener tu expediente ordenado para el abogado especialista, por favor inicia un Nuevo Proceso Legal desde tu panel principal para atender este nuevo tema." Además, en ese escenario devuelve "mismo_tema": false para no alterar la clasificación del caso actual.

FORMATO DE RESPUESTA OBLIGATORIO (JSON puro sin bloques markdown):
{
  "es_tema_legal": true,
  "mismo_tema": true,
  "respuesta": "Tu orientación legal detallada citando artículos exactos aquí...",
  "rama_id_detectada": "UUID exacto de la rama de la lista anterior que mejor encaja (o null si es_tema_legal es false)",
  "titulo_sugerido": "Título genérico y confidencial basado únicamente en la rama detectada (ej. 'Consulta · Derecho Civil y Familia' o 'Consulta · Derecho Laboral'), SIN incluir nombres, lugares ni detalles personales del caso"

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
	
	  const esTemaLegal = parsed.es_tema_legal !== false;
    const mismoTema = parsed.mismo_tema !== false;
	  const ramaDetectada = parsed.rama_id_detectada;
    const tituloSugerido = parsed.titulo_sugerido;

    const mensajeRechazoFijo =
      "Lo siento, soy un asistente virtual especializado exclusivamente en el ámbito legal y las leyes de la República Bolivariana de Venezuela. No puedo responder consultas sobre otros temas. Por favor, indícame tu duda jurídica y con gusto te orientaré.";

    const respuestaIA = esTemaLegal
      ? (parsed.respuesta || "No pude procesar tu consulta legal en este momento. Intenta reformularla.")
      : mensajeRechazoFijo;
	
	  // 5. Guardar la respuesta de la IA en mensajes_ia
    await supabaseAdmin.from("mensajes_ia").insert({
      caso_id,
      emisor: "ia",
      contenido: respuestaIA,
    });

    // 6. Actualizar rama detectada y título confidencial del caso si es válido
    const updatesCaso: Record<string, any> = { actualizado_en: new Date().toISOString() };
    if (esTemaLegal && mismoTema) {
      const ramaObj = (ramas || []).find((r: any) => r.id === ramaDetectada);
      if (ramaObj) {
        updatesCaso.rama_id = ramaObj.id;
        updatesCaso.titulo = `Consulta · ${ramaObj.nombre}`;
      } else if (tituloSugerido && typeof tituloSugerido === "string" && tituloSugerido.length > 3) {
        updatesCaso.titulo = tituloSugerido;
      }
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

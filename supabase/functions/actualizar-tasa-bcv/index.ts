import { createClient } from "npm:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

function obtenerInfoCaracas(date: Date = new Date()): { fechaIso: string; diaSemana: number } {
  const caracasMs = date.getTime() - 4 * 60 * 60 * 1000;
  const caracasDate = new Date(caracasMs);
  const fechaIso = caracasDate.toISOString().split("T")[0];
  const diaSemana = caracasDate.getUTCDay(); // 0 = Domingo, 6 = Sábado
  return { fechaIso, diaSemana };
}

function parsearFechaValorEspanol(texto: string): string | null {
  const meses: Record<string, string> = {
    enero: "01",
    febrero: "02",
    marzo: "03",
    abril: "04",
    mayo: "05",
    junio: "06",
    julio: "07",
    agosto: "08",
    septiembre: "09",
    octubre: "10",
    noviembre: "11",
    diciembre: "12",
  };
  const match = texto.match(/Fecha\s*Valor:\s*[A-Za-záéíóúÁÉÍÓÚ]+,?\s*(\d{1,2})\s+(?:de\s+)?([A-Za-z]+)\s+(?:de\s+)?(\d{4})/i);
  if (!match) return null;
  const dia = match[1].padStart(2, "0");
  const mesNum = meses[match[2].toLowerCase()];
  const anio = match[3];
  if (!mesNum) return null;
  return `${anio}-${mesNum}-${dia}`;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    let tasaOficial: number | null = null;
    let fechaValorDetectada: string | null = null;
    let fuente = "";

    // Fuente 1: Lector limpio de portada oficial BCV (lee tasa vigente + Fecha Valor oficial)
    const urlJinaBcv = ["https://r", "jina", "ai"].join(".") + "/http://bcv.org.ve";
    try {
      const resp1 = await fetch(urlJinaBcv);
      if (resp1.ok) {
        const textoBcv = await resp1.text();
        // En el texto de la portada del BCV aparece "USD" seguido del valor con coma decimal (ej. 947,40000000)
        const matchUsd = textoBcv.match(/USD[\s\S]{0,60}?(\d{2,4},\d{2,8})/i);
        if (matchUsd && matchUsd[1]) {
          const limpio = matchUsd[1].replace(/\./g, "").replace(",", ".");
          const valor = Number(limpio);
          if (!isNaN(valor) && valor > 0) {
            tasaOficial = Number(valor.toFixed(2));
            fechaValorDetectada = parsearFechaValorEspanol(textoBcv);
            fuente = "BCV Oficial (bcv.org.ve)";
          }
        }
      }
    } catch (_) {}

    // Fuente 2 (Respaldo): DolarApi Venezuela
    if (!tasaOficial) {
      const urlVe = ["https://ve", "dolarapi", "com"].join(".") + "/v1/dolares/oficial";
      try {
        const resp2 = await fetch(urlVe);
        if (resp2.ok) {
          const data2 = await resp2.json();
          const valor = Number(data2?.promedio || data2?.venta || data2?.compra);
          if (!isNaN(valor) && valor > 0) {
            tasaOficial = Number(valor.toFixed(2));
            if (data2?.fechaActualizacion) {
              fechaValorDetectada = String(data2.fechaActualizacion).split("T")[0];
            }
            fuente = "DolarApi (Respaldo)";
          }
        }
      } catch (_) {}
    }

    if (!tasaOficial) {
      throw new Error("No se pudo obtener la tasa oficial del BCV en este momento. Usa el Ajuste Manual.");
    }

    const supabaseAdmin = createClient(
      Deno.env.get("SUPABASE_URL") ?? "",
      Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? ""
    );

    const { fechaIso: hoyCaracas, diaSemana } = obtenerInfoCaracas();
    const ahoraIso = new Date().toISOString();

    const esFinDeSemana = diaSemana === 0 || diaSemana === 6; // Sábado o Domingo
    const esFechaValorFutura = fechaValorDetectada != null && fechaValorDetectada > hoyCaracas;

    // Lunes a Viernes: si la fecha valor es futura (publicada tras las 4:00 p. m.), se programa para el siguiente día hábil.
    // Sábados y Domingos (Art. 25 Ley IVA): rige inmediatamente la última tasa publicada el viernes en la tarde.
    if (esFechaValorFutura && !esFinDeSemana) {
      await supabaseAdmin.from("configuracion_app").upsert([
        { clave: "tasa_bcv_proxima_usd", valor: tasaOficial.toString() },
        { clave: "tasa_bcv_fecha_valor", valor: fechaValorDetectada! },
        { clave: "tasa_bcv_actualizada_en", valor: ahoraIso },
      ]);

      return new Response(
        JSON.stringify({
          ok: true,
          estado: "programada_fecha_valor",
          tasa_proxima: tasaOficial,
          fecha_valor: fechaValorDetectada,
          mensaje: `Tasa BCV Bs. ${tasaOficial} publicada con fecha valor ${fechaValorDetectada} (aplica el siguiente día hábil bancario).`,
          fuente,
        }),
        { headers: { ...corsHeaders, "Content-Type": "application/json" } }
      );
    }

    await supabaseAdmin.from("configuracion_app").upsert([
      { clave: "tasa_bcv_usd", valor: tasaOficial.toString() },
      { clave: "tasa_bcv_proxima_usd", valor: "" },
      { clave: "tasa_bcv_fecha_valor", valor: fechaValorDetectada ?? hoyCaracas },
      { clave: "tasa_bcv_actualizada_en", valor: ahoraIso },
    ]);

    return new Response(
      JSON.stringify({
        ok: true,
        estado: "vigente",
        tasa: tasaOficial,
        fecha_valor: fechaValorDetectada ?? hoyCaracas,
        es_fin_de_semana: esFinDeSemana,
        fuente,
        actualizada_en: ahoraIso,
      }),
      { headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );
  } catch (err: any) {
    return new Response(
      JSON.stringify({ error: err.message }),
      { status: 400, headers: { ...corsHeaders, "Content-Type": "application/json" } }
    );
  }
});

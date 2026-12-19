import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../main.dart';
import '../../config/app_theme.dart';
import '../../utils/form_helpers.dart';

class AdminAbogadosTab extends StatefulWidget {
  const AdminAbogadosTab({super.key});

  @override
  State<AdminAbogadosTab> createState() => _AdminAbogadosTabState();
}

class _AdminAbogadosTabState extends State<AdminAbogadosTab> {
  bool _cargando = true;
  List<Map<String, dynamic>> _abogados = [];
  List<Map<String, dynamic>> _categorias = [];
  List<Map<String, dynamic>> _ramas = [];

  String _busqueda = '';
  String _filtroEstado = 'todos';

  @override
  void initState() {
    super.initState();
    _cargarCatalogo();
  }

  Future<void> _cargarCatalogo() async {
    setState(() => _cargando = true);
    try {
      final resAbg = await supabase
          .from('abogados')
          .select('*, categorias_asesoria(id, nombre_mostrar, precio_minimo, precio_maximo), ramas_derecho!abogados_rama_id_fkey(id, nombre), abogado_ramas(rama_id, ramas_derecho(id, nombre))')
          .order('nombre_completo');
      final resCat = await supabase.from('categorias_asesoria').select().order('precio_minimo');
      final resRamas = await supabase.from('ramas_derecho').select().order('nombre');

      setState(() {
        _abogados = List<Map<String, dynamic>>.from(resAbg);
        _categorias = List<Map<String, dynamic>>.from(resCat);
        _ramas = List<Map<String, dynamic>>.from(resRamas);
        _cargando = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _cargando = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error al cargar catálogo: $e')));
      }
    }
  }

  Future<void> _toggleRamaActiva(Map<String, dynamic> rama, bool nuevoValor) async {
    try {
      await supabase.from('ramas_derecho').update({'activa': nuevoValor}).eq('id', rama['id']);
      setState(() {
        rama['activa'] = nuevoValor;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              nuevoValor
                  ? 'Rama "${rama['nombre']}" activada para clientes e IA'
                  : 'Rama "${rama['nombre']}" desactivada',
            ),
            backgroundColor: nuevoValor ? Colors.green : Colors.orange.shade800,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error al actualizar rama: $e')));
      }
    }
  }

  void _abrirFormularioAbogado({Map<String, dynamic>? abogadoExistente}) {
    final esEdicion = abogadoExistente != null;
    final formKey = GlobalKey<FormState>();

    final ramasActivas = _ramas.where((r) => r['activa'] != false).toList();
    final idsRamasActivas = ramasActivas.map((r) => r['id'].toString()).toSet();

    // Cargar todas las ramas asignadas al abogado (filtrando las que siguen activas)
    final Set<String> ramasSeleccionadas = {};
    if (abogadoExistente != null) {
      final rel = abogadoExistente['abogado_ramas'] as List? ?? [];
      for (final item in rel) {
        final rId = item['rama_id']?.toString();
        if (rId != null && idsRamasActivas.contains(rId)) {
          ramasSeleccionadas.add(rId);
        }
      }
      final rPrincipal = abogadoExistente['rama_id']?.toString();
      if (rPrincipal != null && idsRamasActivas.contains(rPrincipal)) {
        ramasSeleccionadas.add(rPrincipal);
      }
    }

    final nombreCtrl = TextEditingController(text: abogadoExistente?['nombre_completo'] ?? '');
    final emailCtrl = TextEditingController(text: abogadoExistente?['email'] ?? '');
    final telCtrl = TextEditingController(text: abogadoExistente?['telefono'] ?? '');
    final inpreCtrl = TextEditingController(text: abogadoExistente?['numero_inpre'] ?? '');
    final tarifaCtrl = TextEditingController(
      text: abogadoExistente != null ? abogadoExistente['tarifa_personalizada'].toString() : '',
    );
    final bioCtrl = TextEditingController(text: abogadoExistente?['especialidad_descripcion'] ?? '');

    String estadoVenezuela = abogadoExistente?['estado_venezuela'] ?? 'Distrito Capital';

    String? categoriaId = abogadoExistente?['categoria_id'] ?? (_categorias.isNotEmpty ? _categorias.first['id'] : null);
    bool activo = abogadoExistente?['activo'] ?? true;

    Map<String, dynamic>? getCategoriaActual() {
      if (categoriaId == null) return null;
      return _categorias.firstWhere((c) => c['id'] == categoriaId, orElse: () => {});
    }

    if (!esEdicion && categoriaId != null) {
      final cat = getCategoriaActual();
      if (cat != null && cat['precio_minimo'] != null) {
        tarifaCtrl.text = cat['precio_minimo'].toString();
      }
    }

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          final catActual = getCategoriaActual();
          final minPrecio = num.tryParse(catActual?['precio_minimo']?.toString() ?? '0') ?? 0;
          final maxPrecio = num.tryParse(catActual?['precio_maximo']?.toString() ?? '9999') ?? 9999;

          return AlertDialog(
            title: Text(esEdicion ? 'Editar Abogado' : 'Registrar Abogado Especialista'),
            content: SizedBox(
              width: 520,
              child: Form(
                key: formKey,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextFormField(
                        controller: nombreCtrl,
                        decoration: const InputDecoration(labelText: 'Nombre Completo *'),
                        validator: (v) => v == null || v.trim().length < 3 ? 'Ingresa el nombre completo' : null,
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(
                          labelText: 'Correo Electrónico *',
                          helperText: 'Debe coincidir con el correo con el que inicia sesión el abogado',
                        ),
                        validator: FormValidators.validarEmail,
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: telCtrl,
                              keyboardType: TextInputType.phone,
                              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+\s\-()]'))],
                              decoration: const InputDecoration(labelText: 'Teléfono Móvil *'),
                              validator: FormValidators.validarTelefono,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextFormField(
                              controller: inpreCtrl,
                              decoration: const InputDecoration(labelText: 'N° Inpreabogado'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String>(
                        isExpanded: true,
                        value: FormValidators.estadosVenezuela.contains(estadoVenezuela)
                            ? estadoVenezuela
                            : 'Distrito Capital',
                        decoration: const InputDecoration(
                          labelText: 'Estado de Residencia / Ejercicio *',
                          prefixIcon: Icon(Icons.location_on_outlined),
                        ),
                        items: FormValidators.estadosVenezuela
                            .map((est) => DropdownMenuItem<String>(value: est, child: Text(est)))
                            .toList(),
                        onChanged: (val) => setModalState(() => estadoVenezuela = val ?? 'Distrito Capital'),
                      ),

                      const SizedBox(height: 14),
                      const Text(
                        'Especialidades (Selecciona 1 o varias ramas activas) *',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: ramasActivas.map((r) {
                          final rId = r['id'].toString();
                          final seleccionada = ramasSeleccionadas.contains(rId);
                          return FilterChip(
                            label: Text(r['nombre']),
                            selected: seleccionada,
                            onSelected: (bool val) {
                              setModalState(() {
                                if (val) {
                                  ramasSeleccionadas.add(rId);
                                } else {
                                  ramasSeleccionadas.remove(rId);
                                }
                              });
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        isExpanded: true,
                        value: _categorias.any((c) => c['id'] == categoriaId)
                            ? categoriaId
                            : (_categorias.isNotEmpty ? _categorias.first['id'] : null),
                        decoration: const InputDecoration(labelText: 'Categoría / Nivel *'),
                        items: _categorias
                            .map((c) => DropdownMenuItem<String>(
                                  value: c['id'],
                                  child: Text('${c['nombre_mostrar']} (USD ${c['precio_minimo']} - ${c['precio_maximo']})'),
                                ))
                            .toList(),
                        onChanged: (val) {
                          setModalState(() {
                            categoriaId = val;
                            final nuevaCat = _categorias.firstWhere((c) => c['id'] == val);
                            tarifaCtrl.text = nuevaCat['precio_minimo'].toString();
                          });
                        },
                      ),
                      const SizedBox(height: 10),
                      TextFormField(
                        controller: tarifaCtrl,
keyboardType: const TextInputType.numberWithOptions(decimal: true),
inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d+.?\d{0,2}'))],
decoration: InputDecoration(
labelText: 'Tarifa por Hora (USD) *',
helperText: 'Rango permitido: USD $minPrecio a $maxPrecio',
),
validator: (val) {
final numVal = num.tryParse(val ?? '');
if (numVal == null) return 'Ingresa un monto válido';
if (numVal < minPrecio || numVal > maxPrecio) {
return 'La tarifa debe estar entre USD $minPrecio y $maxPrecio';
}
return null;
},
),
const SizedBox(height: 10),
TextFormField(
controller: bioCtrl,
maxLines: 3,
decoration: const InputDecoration(labelText: 'Resumen de experiencia profesional'),
),
SwitchListTile(
title: const Text('Abogado activo en catálogo'),
value: activo,
onChanged: (val) => setModalState(() => activo = val),
),
],
),
),
),
),
actions: [
TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
FilledButton(
onPressed: () async {
if (!formKey.currentState!.validate()) return;
if (ramasSeleccionadas.isEmpty) {
ScaffoldMessenger.of(context).showSnackBar(
const SnackBar(content: Text('Selecciona al menos una especialidad'), backgroundColor: Colors.red),
);
return;
}
final ramaPrincipalId = ramasSeleccionadas.first;
final payload = {
'nombre_completo': nombreCtrl.text.trim(),
'email': emailCtrl.text.trim().toLowerCase(),
'telefono': telCtrl.text.trim().replaceAll(RegExp(r'[\s-()]'), ''),
'numero_inpre': inpreCtrl.text.trim(),
'estado_venezuela': estadoVenezuela,
'rama_id': ramaPrincipalId,
'categoria_id': categoriaId,
'tarifa_personalizada': double.parse(tarifaCtrl.text.trim()),
'especialidad_descripcion': bioCtrl.text.trim().isEmpty
? 'Abogado especialista colegiado'
: bioCtrl.text.trim(),
'activo': activo,
};
try {
String abogadoIdGuardado;
if (esEdicion) {
abogadoIdGuardado = abogadoExistente['id'].toString();
await supabase.from('abogados').update(payload).eq('id', abogadoIdGuardado);
} else {
final ins = await supabase.from('abogados').insert(payload).select('id').single();
abogadoIdGuardado = ins['id'].toString();
}
// Sincronizar tabla puente abogado_ramas
await supabase.from('abogado_ramas').delete().eq('abogado_id', abogadoIdGuardado);
final filasRamas = ramasSeleccionadas
.map((rId) => {'abogado_id': abogadoIdGuardado, 'rama_id': rId})
.toList();
await supabase.from('abogado_ramas').insert(filasRamas);
if (mounted) {
Navigator.pop(ctx);
_cargarCatalogo();
ScaffoldMessenger.of(context).showSnackBar(
SnackBar(
content: Text(esEdicion ? 'Abogado actualizado' : 'Abogado registrado'),
backgroundColor: Colors.green,
),
);
}
} catch (e) {
if (mounted) {
ScaffoldMessenger.of(context).showSnackBar(
SnackBar(content: Text('Error al guardar: $e'), backgroundColor: Colors.red),
);
}
}
},
child: const Text('Guardar'),
),
],
);
},
),
);
}

  void _gestionarCalendario(Map<String, dynamic> abogado) {
    DateTime fechaSeleccionada = DateTime.now().add(const Duration(days: 1));
    TimeOfDay horaInicio = const TimeOfDay(hour: 9, minute: 0);

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          final fechaStr = fechaSeleccionada.toIso8601String().split('T').first;
          final iniStr = '${horaInicio.hour.toString().padLeft(2, '0')}:${horaInicio.minute.toString().padLeft(2, '0')}:00';
          final horaFin = TimeOfDay(hour: (horaInicio.hour + 1) % 24, minute: horaInicio.minute);
          final finStr = '${horaFin.hour.toString().padLeft(2, '0')}:${horaFin.minute.toString().padLeft(2, '0')}:00';

          return AlertDialog(
            title: Text('Agenda · ${abogado['nombre_completo']}'),
            content: SizedBox(
              width: 460,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Agregar bloque disponible de 1 hora:', style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.calendar_today),
                          label: Text(fechaStr),
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: fechaSeleccionada,
                              firstDate: DateTime.now(),
                              lastDate: DateTime.now().add(const Duration(days: 90)),
                            );
                            if (picked != null) setModalState(() => fechaSeleccionada = picked);
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.access_time),
                          label: Text('${iniStr.substring(0, 5)} - ${finStr.substring(0, 5)}'),
                          onPressed: () async {
                            final picked = await showTimePicker(context: context, initialTime: horaInicio);
                            if (picked != null) setModalState(() => horaInicio = picked);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      icon: const Icon(Icons.add),
                      label: const Text('Añadir Bloque al Calendario'),
                      onPressed: () async {
                        await supabase.from('disponibilidad_abogados').insert({
                          'abogado_id': abogado['id'],
                          'fecha': fechaStr,
                          'hora_inicio': iniStr,
                          'hora_fin': finStr,
                        });
                        setModalState(() {});
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Bloque horario agregado'), backgroundColor: Colors.green),
                          );
                        }
                      },
                    ),
                  ),
                  const Divider(height: 24),
                  const Text('Próximos bloques registrados:', style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  FutureBuilder(
                    future: supabase
                        .from('disponibilidad_abogados')
                        .select()
                        .eq('abogado_id', abogado['id'])
                        .gte('fecha', DateTime.now().toIso8601String().split('T').first)
                        .order('fecha')
                        .order('hora_inicio'),
                    builder: (context, snapshot) {
                      if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
                      final bloques = List<Map<String, dynamic>>.from(snapshot.data as List);
                      if (bloques.isEmpty) return const Text('No hay horarios cargados aún.');
                      return SizedBox(
                        height: 180,
                        child: ListView.builder(
                          itemCount: bloques.length,
                          itemBuilder: (context, idx) {
                            final b = bloques[idx];
                            final ocupado = b['reservado'] == true;
                            return ListTile(
                              dense: true,
                              leading: Icon(ocupado ? Icons.lock : Icons.event_available, color: ocupado ? Colors.red : Colors.green),
                              title: Text('${b['fecha']} · ${b['hora_inicio'].toString().substring(0, 5)} - ${b['hora_fin'].toString().substring(0, 5)}'),
                              trailing: ocupado
                                  ? const Text('Reservado', style: TextStyle(color: Colors.red, fontSize: 12))
                                  : IconButton(
                                      icon: const Icon(Icons.delete_outline, size: 18),
                                      onPressed: () async {
                                        await supabase.from('disponibilidad_abogados').delete().eq('id', b['id']);
                                        setModalState(() {});
                                      },
                                    ),
                            );
                          },
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cerrar')),
            ],
          );
        },
      ),
    );
  }

  Future<void> _abrirConfigSuscripcionesYWeb() async {
    final cfgRows = await supabase.from('configuracion_app').select().inFilter('clave', [
      'url_portal_web',
      'suscripcion_abogado_mensual_usd',
      'suscripcion_abogado_anual_usd',
      'suscripcion_modalidad_activa',
    ]);

    String urlWeb = 'https://netlify.app';
    String montoMensual = '25.00';
    String montoAnual = '240.00';
    String modalidad = 'ambas';

    for (final r in (cfgRows as List)) {
      if (r['clave'] == 'url_portal_web') urlWeb = r['valor'].toString();
      if (r['clave'] == 'suscripcion_abogado_mensual_usd') montoMensual = r['valor'].toString();
      if (r['clave'] == 'suscripcion_abogado_anual_usd') montoAnual = r['valor'].toString();
      if (r['clave'] == 'suscripcion_modalidad_activa') modalidad = r['valor'].toString();
    }

    final urlCtrl = TextEditingController(text: urlWeb);
    final menCtrl = TextEditingController(text: montoMensual);
    final anuCtrl = TextEditingController(text: montoAnual);

    if (!mounted) return;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          title: const Text('Suscripciones de Abogados y URL Web'),
          content: SizedBox(
            width: 500,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: urlCtrl,
                    decoration: const InputDecoration(
                      labelText: 'URL del Portal Web (Para botón en App Móvil)',
                      helperText: 'Actualízala aquí cuando compres tu dominio definitivo',
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: modalidad,
                    decoration: const InputDecoration(labelText: 'Planes de Suscripción Habilitados'),
                    items: const [
                      DropdownMenuItem(value: 'ambas', child: Text('Ambas (Mensual y Anual)')),
                      DropdownMenuItem(value: 'mensual', child: Text('Solo Suscripción Mensual')),
                      DropdownMenuItem(value: 'anual', child: Text('Solo Suscripción Anual')),
                    ],
                    onChanged: (v) => setModalState(() => modalidad = v ?? 'ambas'),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: menCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(labelText: 'Tarifa Mensual (USD)'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: anuCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(labelText: 'Tarifa Anual (USD)'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            FilledButton(
              onPressed: () async {
                await supabase.from('configuracion_app').upsert([
                  {'clave': 'url_portal_web', 'valor': urlCtrl.text.trim()},
                  {'clave': 'suscripcion_abogado_mensual_usd', 'valor': menCtrl.text.trim()},
                  {'clave': 'suscripcion_abogado_anual_usd', 'valor': anuCtrl.text.trim()},
                  {'clave': 'suscripcion_modalidad_activa', 'valor': modalidad},
                ]);
                if (mounted) {
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Configuración de suscripciones y portal guardada'), backgroundColor: Colors.green),
                  );
                }
              },
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _abrirPdfRecaudo(String ruta) async {
    try {
      final signedUrl = await supabase.storage.from('recaudos_abogados').createSignedUrl(ruta, 3600);
      await launchUrl(Uri.parse(signedUrl), mode: LaunchMode.externalApplication);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error al abrir PDF: $e')));
      }
    }
  }

  Future<void> _verRecaudosYSuscripcionAbogado(Map<String, dynamic> abg) async {
    final recaudos = Map<String, dynamic>.from(abg['recaudos_pdf'] ?? {});
    final banco = Map<String, dynamic>.from(abg['datos_bancarios'] ?? {});
    final especializaciones = List<dynamic>.from(recaudos['especializaciones'] ?? []);

    final resSus = await supabase
        .from('suscripciones_abogados')
        .select()
        .eq('abogado_id', abg['id'])
        .order('creado_en', ascending: false);
    final suscripciones = List<Map<String, dynamic>>.from(resSus);

    if (!mounted) return;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Expediente y Suscripción · ${abg['nombre_completo']}'),
        content: SizedBox(
          width: 560,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('1. Recaudos Legales (PDF)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                const SizedBox(height: 6),
                if (recaudos.isEmpty)
                  const Text('Registrado directamente por el administrador (sin PDFs adjuntos).')
                else ...[
                  if (recaudos['cedula'] != null)
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.picture_as_pdf, color: Colors.red),
                      title: const Text('Cédula de Identidad'),
                      trailing: const Icon(Icons.open_in_new),
                      onTap: () => _abrirPdfRecaudo(recaudos['cedula']),
                    ),
                  if (recaudos['inpre'] != null)
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.picture_as_pdf, color: Colors.red),
                      title: const Text('Carnet / Constancia INPREABOGADO'),
                      trailing: const Icon(Icons.open_in_new),
                      onTap: () => _abrirPdfRecaudo(recaudos['inpre']),
                    ),
                  if (recaudos['titulo_fondo_negro'] != null)
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.picture_as_pdf, color: Colors.red),
                      title: const Text('Título de Abogado (Fondo Negro)'),
                      trailing: const Icon(Icons.open_in_new),
                      onTap: () => _abrirPdfRecaudo(recaudos['titulo_fondo_negro']),
                    ),
                  ...especializaciones.asMap().entries.map((entry) => ListTile(
                        dense: true,
                        leading: const Icon(Icons.picture_as_pdf, color: Colors.blue),
                        title: Text('Especialización / Postgrado #${entry.key + 1}'),
                        trailing: const Icon(Icons.open_in_new),
                        onTap: () => _abrirPdfRecaudo(entry.value.toString()),
                      )),
                ],

                const Divider(height: 24),
                const Text('2. Datos Bancarios para Pago de Honorarios', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                const SizedBox(height: 6),
                if (banco.isEmpty)
                  const Text('Sin datos bancarios registrados aún.')
                else
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(8)),
                    child: Text(
                      'Banco: ${banco['banco'] ?? 'N/A'}\nTitular C.I./RIF: ${banco['documento_titular'] ?? 'N/A'}\nPago Móvil: ${banco['telefono_pago_movil'] ?? 'N/A'}\nCuenta: ${banco['numero_cuenta'] ?? 'N/A'}',
                    ),
                  ),

                const Divider(height: 24),
                const Text('3. Reportes de Pago de Suscripción', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                const SizedBox(height: 6),
                if (suscripciones.isEmpty)
                  const Text('Sin reportes de suscripción registrados.')
                else
                  ...suscripciones.map((s) {
                    final est = s['estado'] ?? 'pendiente';
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Plan ${s['modalidad'].toString().toUpperCase()} · USD ${s['monto_usd']} (${est.toString().toUpperCase()})',
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            Text('${s['metodo_pago']} · Ref: ${s['referencia']}'),
                            Text('Experiencia declarada: ${abg['anos_experiencia'] ?? 0} años', style: const TextStyle(fontSize: 12, color: Colors.black54)),
                            const SizedBox(height: 8),
                            if (est == 'pendiente')
                              FilledButton.icon(
                                icon: const Icon(Icons.verified, size: 16),
                                label: const Text('Aprobar Suscripción y Activar Abogado'),
                                onPressed: () async {
                                  await supabase
                                      .from('suscripciones_abogados')
                                      .update({'estado': 'aprobado'})
                                      .eq('id', s['id']);
                                  await supabase
                                      .from('abogados')
                                      .update({'activo': true, 'estado_verificacion': 'aprobado'})
                                      .eq('id', abg['id']);

                                  if (mounted) {
                                    Navigator.pop(ctx);
                                    _cargarCatalogo();
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text('Suscripción aprobada y abogado activado en catálogo'),
                                        backgroundColor: Colors.green,
                                      ),
                                    );
                                  }
                                },
                              ),
                          ],
                        ),
                      ),
                    );
                  }),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cerrar')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando) return const Center(child: CircularProgressIndicator());

    final ramasActivasCount = _ramas.where((r) => r['activa'] != false).length;

    final abogadosFiltrados = _abogados.where((abg) {
      final estaActivo = abg['activo'] == true;
      if (_filtroEstado == 'activos' && !estaActivo) return false;
      if (_filtroEstado == 'inactivos' && estaActivo) return false;

      if (_busqueda.trim().isNotEmpty) {
        final q = _busqueda.trim().toLowerCase();
        final nombre = (abg['nombre_completo'] ?? '').toString().toLowerCase();
        final email = (abg['email'] ?? '').toString().toLowerCase();
        final inpre = (abg['numero_inpre'] ?? '').toString().toLowerCase();
        final rama = (abg['ramas_derecho']?['nombre'] ?? '').toString().toLowerCase();
        return nombre.contains(q) || email.contains(q) || inpre.contains(q) || rama.contains(q);
      }
      return true;
    }).toList();

    return RefreshIndicator(
      onRefresh: _cargarCatalogo,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            margin: const EdgeInsets.only(bottom: 16),
            child: ExpansionTile(
              leading: Icon(Icons.account_tree, color: AppColors.primario),
              title: const Text('Ramas del Derecho (Activar / Desactivar)', style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text('$ramasActivasCount de ${_ramas.length} ramas activas para clientes e IA'),
              children: [
                const Divider(height: 1),
                ..._ramas.map((rama) {
                  final activa = rama['activa'] != false;
                  return SwitchListTile(
                    title: Text(rama['nombre'], style: const TextStyle(fontWeight: FontWeight.w500)),
                    subtitle: Text(
                      activa ? 'Visible en catálogo y clasificación IA' : 'Oculta en catálogo e IA',
                      style: TextStyle(fontSize: 12, color: activa ? Colors.green.shade700 : Colors.grey),
                    ),
                    value: activa,
                    onChanged: (val) => _toggleRamaActiva(rama, val),
                  );
                }),
              ],
            ),
          ),

          Card(
            margin: const EdgeInsets.only(bottom: 16),
            child: ListTile(
              leading: Icon(Icons.workspace_premium, color: AppColors.secundario),
              title: const Text('Suscripciones de Abogados y URL Web', style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: const Text('Configurar tarifas Mensual/Anual y enlace del portal web'),
              trailing: const Icon(Icons.chevron_right),
              onTap: _abrirConfigSuscripcionesYWeb,
            ),
          ),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Directorio de Abogados (${abogadosFiltrados.length})', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              FilledButton.icon(
                onPressed: () => _abrirFormularioAbogado(),
                icon: const Icon(Icons.person_add),
                label: const Text('Nuevo Abogado'),
              ),
            ],
          ),
          const SizedBox(height: 12),

          TextField(
            decoration: InputDecoration(
              labelText: 'Buscar abogado por nombre, correo, Inpre o rama...',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _busqueda.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () => setState(() => _busqueda = ''),
                    )
                  : null,
            ),
            onChanged: (v) => setState(() => _busqueda = v),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: Text('Todos (${_abogados.length})'),
                selected: _filtroEstado == 'todos',
                onSelected: (bool sel) => setState(() => _filtroEstado = 'todos'),
              ),
              ChoiceChip(
                label: Text('Activos (${_abogados.where((a) => a['activo'] == true).length})'),
                selected: _filtroEstado == 'activos',
                onSelected: (bool sel) => setState(() => _filtroEstado = 'activos'),
              ),
              ChoiceChip(
                label: Text('Inactivos (${_abogados.where((a) => a['activo'] != true).length})'),
                selected: _filtroEstado == 'inactivos',
                onSelected: (bool sel) => setState(() => _filtroEstado = 'inactivos'),
              ),
            ],
          ),
          const SizedBox(height: 12),

          if (abogadosFiltrados.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: Text('No se encontraron abogados con ese filtro.')),
            )
          else
            ...abogadosFiltrados.map((abg) {
              final activo = abg['activo'] == true;
              final relRamas = abg['abogado_ramas'] as List? ?? [];
              final nombresRamas = relRamas
                  .map((item) => item['ramas_derecho']?['nombre']?.toString() ?? '')
                  .where((n) => n.isNotEmpty)
                  .toList();
              final ramaNombre = nombresRamas.isNotEmpty
                  ? nombresRamas.join(', ')
                  : (abg['ramas_derecho']?['nombre'] ?? 'Sin rama');
              final catNombre = abg['categorias_asesoria']?['nombre_mostrar'] ?? '';
              final tarifa = abg['tarifa_personalizada'];
              final email = abg['email'];
              final inpre = abg['numero_inpre'] ?? 'N/A';
              final estado = abg['estado_venezuela'] ?? 'Distrito Capital';

              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: activo ? AppColors.primario : Colors.grey,
                    foregroundColor: Colors.white,
                    child: const Icon(Icons.gavel),
                  ),
                  title: Text(
                    '${abg['nombre_completo']} ${activo ? '' : '(Inactivo)'}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    '$ramaNombre · $catNombre · USD $tarifa/h\n$email · Inpre: $inpre · 📍 $estado',
                  ),
                  isThreeLine: true,
                  trailing: Wrap(
                    spacing: 4,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.calendar_month, color: Colors.teal),
                        tooltip: 'Configurar Horarios Disponibles',
                        onPressed: () => _gestionarCalendario(abg),
                      ),
                      IconButton(
                        icon: const Icon(Icons.edit),
                        tooltip: 'Editar Perfil y Tarifa',
                        onPressed: () => _abrirFormularioAbogado(abogadoExistente: abg),
                      ),
                      IconButton(
                       icon: Icon(
                       Icons.verified_user,
                       color: (abg['estado_verificacion'] == 'pendiente') ? Colors.orange.shade800 : Colors.indigo,
                     ),
                     tooltip: 'Revisar Recaudos PDF, Banco y Suscripción',
                     onPressed: () => _verRecaudosYSuscripcionAbogado(abg),
                     ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}


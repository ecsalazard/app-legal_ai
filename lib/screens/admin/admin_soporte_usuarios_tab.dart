import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../main.dart';
import '../../utils/form_helpers.dart';

class AdminSoporteUsuariosTab extends StatefulWidget {
  const AdminSoporteUsuariosTab({super.key});

  @override
  State<AdminSoporteUsuariosTab> createState() => _AdminSoporteUsuariosTabState();
}

class _AdminSoporteUsuariosTabState extends State<AdminSoporteUsuariosTab> {
  bool _cargando = true;
  String _emailSoporte = 'superadmin@legalai.com';
  List<Map<String, dynamic>> _tickets = [];
  List<Map<String, dynamic>> _usuariosStaff = [];

  @override
  void initState() {
    super.initState();
    _cargarTodo();
  }

  Future<void> _cargarTodo() async {
    setState(() => _cargando = true);
    try {
      final cfgRes = await supabase
          .from('configuracion_app')
          .select('valor')
          .eq('clave', 'email_soporte')
          .maybeSingle();

      final resTickets = await supabase
          .from('tickets_soporte')
          .select('*, perfiles(nombre_completo, email, telefono, rol)')
          .order('creado_en', ascending: false);

      final resStaff = await supabase
          .from('perfiles')
          .select()
          .inFilter('rol', ['admin', 'superadmin', 'abogado'])
          .order('creado_en', ascending: false);

      setState(() {
        if (cfgRes != null) _emailSoporte = cfgRes['valor'].toString();
        _tickets = List<Map<String, dynamic>>.from(resTickets);
        _usuariosStaff = List<Map<String, dynamic>>.from(resStaff);
        _cargando = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _cargando = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

    Future<void> _abrirPanelSeguimientoInactivos() async {
    // Cargar parámetros actuales
    final cfgRows = await supabase
        .from('configuracion_app')
        .select()
        .inFilter('clave', ['dias_seguimiento_inactivos', 'asunto_correo_seguimiento', 'cuerpo_correo_seguimiento']);

    int diasEspera = 7;
    String asunto = 'Recordatorio: Tienes consultas de orientación legal disponibles en Iurix';
    String cuerpo = '';

    for (final row in (cfgRows as List)) {
      if (row['clave'] == 'dias_seguimiento_inactivos') diasEspera = int.tryParse(row['valor'].toString()) ?? 7;
      if (row['clave'] == 'asunto_correo_seguimiento') asunto = row['valor'].toString();
      if (row['clave'] == 'cuerpo_correo_seguimiento') cuerpo = row['valor'].toString();
    }

    final diasCtrl = TextEditingController(text: diasEspera.toString());
    final asuntoCtrl = TextEditingController(text: asunto);
    final cuerpoCtrl = TextEditingController(text: cuerpo);

    Future<List<Map<String, dynamic>>> buscarElegibles(int dias) async {
      final fechaLimite = DateTime.now().subtract(Duration(days: dias)).toIso8601String();
      final clientesRes = await supabase
          .from('perfiles')
          .select('id, email, creado_en')
          .eq('rol', 'cliente')
          .eq('notificaciones_activas', true)
          .isFilter('seguimiento_enviado_en', null)
          .lte('creado_en', fechaLimite);

      final candidatos = List<Map<String, dynamic>>.from(clientesRes);
      if (candidatos.isEmpty) return [];

      // Verificar quiénes NO han creado ningún caso o no han agotado sus primeras 3 preguntas
      final elegibles = <Map<String, dynamic>>[];
      for (final c in candidatos) {
        final casos = await supabase.from('casos_legales').select('id').eq('cliente_id', c['id']);
        if ((casos as List).isEmpty) {
          elegibles.add(c);
        }
      }
      return elegibles;
    }

    List<Map<String, dynamic>> listaElegibles = await buscarElegibles(diasEspera);
    bool enviando = false;

    if (!mounted) return;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          title: const Text('Seguimiento Cordial (Clientes sin Consultas)'),
          content: SizedBox(
            width: 540,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.blue.shade50,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.people_outline, color: Color(0xFF1B365D)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Clientes elegibles ahora mismo: ${listaElegibles.length} (registrados hace más de ${diasCtrl.text} días sin consultas y sin recordatorio previo).',
                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: diasCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Días transcurridos desde registro'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.refresh),
                        label: const Text('Recalcular'),
                        onPressed: () async {
                          final nuevosDias = int.tryParse(diasCtrl.text.trim()) ?? 7;
                          final res = await buscarElegibles(nuevosDias);
                          setModalState(() => listaElegibles = res);
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: asuntoCtrl,
                    decoration: const InputDecoration(labelText: 'Asunto del correo (Neutro)'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: cuerpoCtrl,
                    maxLines: 6,
                    decoration: const InputDecoration(
                      labelText: 'Plantilla del mensaje (Sin nombres ni tono comercial)',
                      alignLabelWithHint: true,
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: enviando ? null : () => Navigator.pop(ctx), child: const Text('Cerrar')),
            FilledButton.icon(
              icon: const Icon(Icons.mark_email_read),
              label: Text(enviando ? 'Enviando...' : 'Enviar a ${listaElegibles.length} Clientes'),
              onPressed: (enviando || listaElegibles.isEmpty)
                  ? null
                  : () async {
                      setModalState(() => enviando = true);
                      try {
                        // Guardar configuración actualizada
                        await supabase.from('configuracion_app').upsert([
                          {'clave': 'dias_seguimiento_inactivos', 'valor': diasCtrl.text.trim()},
                          {'clave': 'asunto_correo_seguimiento', 'valor': asuntoCtrl.text.trim()},
                          {'clave': 'cuerpo_correo_seguimiento', 'valor': cuerpoCtrl.text.trim()},
                        ]);

                        final emails = listaElegibles.map((e) => e['email'].toString()).toList();
                        final ids = listaElegibles.map((e) => e['id'].toString()).toList();

                        await supabase.functions.invoke(
                          'enviar-notificacion-email',
                          body: {
                            'tipo': 'seguimiento_inactivos',
                            'destinatarios': emails,
                            'asunto': asuntoCtrl.text.trim(),
                            'mensaje': cuerpoCtrl.text.trim(),
                          },
                        );

                        // Marcar fecha de envío para no volver a enviarles
                        await supabase
                            .from('perfiles')
                            .update({'seguimiento_enviado_en': DateTime.now().toIso8601String()})
                            .inFilter('id', ids);

                        if (mounted) {
                          Navigator.pop(ctx);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Recordatorio neutro enviado a ${emails.length} clientes.'),
                              backgroundColor: Colors.green,
                            ),
                          );
                        }
                      } catch (e) {
                        setModalState(() => enviando = false);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Error al enviar: $e'), backgroundColor: Colors.red),
                          );
                        }
                      }
                    },
            ),
          ],
        ),
      ),
    );
  }

  void _editarEmailSoporte() {
    final ctrl = TextEditingController(text: _emailSoporte);
    final formKey = GlobalKey<FormState>();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Correo Receptor de Tickets'),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: ctrl,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
              labelText: 'Correo electrónico de soporte',
              helperText: 'Aquí llegarán las notificaciones cuando un cliente o abogado envíe ayuda.',
            ),
            validator: FormValidators.validarEmail,
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              await supabase.from('configuracion_app').upsert({
                'clave': 'email_soporte',
                'valor': ctrl.text.trim().toLowerCase(),
                'actualizado_en': DateTime.now().toIso8601String(),
              });
              if (mounted) {
                Navigator.pop(ctx);
                _cargarTodo();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Correo de soporte actualizado'), backgroundColor: Colors.green),
                );
              }
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
  }

  void _gestionarTicket(Map<String, dynamic> ticket) {
    ScaffoldMessenger.of(context).clearSnackBars();
    String estadoTicket = ticket['estado'] ?? 'abierto';
    final nuevaNotaCtrl = TextEditingController();
    final List<dynamic> historial = List<dynamic>.from(ticket['historial_seguimiento'] ?? []);

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          title: Text('Ticket · ${ticket['asunto']}'),
          content: SizedBox(
            width: 500,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'De: ${ticket['perfiles']?['nombre_completo']} (${ticket['perfiles']?['rol']?.toString().toUpperCase()}) · ${ticket['perfiles']?['email']}',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  // Mensaje inicial del usuario
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.blue.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.blue.shade200),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Solicitud inicial:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                        const SizedBox(height: 4),
                        Text(ticket['mensaje'] ?? ''),
                      ],
                    ),
                  ),
                  // Historial cronológico de respuestas y cambios de estado
                  if (historial.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    const Text('Historial de Seguimiento:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                    const SizedBox(height: 6),
                    ...historial.map((item) {
                      final esAdmin = item['autor'] == 'admin';
                      final fechaRaw = (item['fecha'] ?? '').toString();
                      final fechaCorta = fechaRaw.length >= 16 ? fechaRaw.substring(0, 16).replaceFirst('T', ' ') : fechaRaw;
                      return Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: esAdmin ? Colors.green.shade50 : Colors.grey.shade100,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: esAdmin ? Colors.green.shade200 : Colors.grey.shade300),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  esAdmin ? '🛡️ Soporte Admin' : '👤 Usuario',
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11),
                                ),
                                Text(fechaCorta, style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(item['mensaje'] ?? '', style: const TextStyle(fontSize: 13)),
                          ],
                        ),
                      );
                    }),
                  ],
                  const Divider(height: 24),
                  DropdownButtonFormField<String>(
                    value: estadoTicket,
                    decoration: const InputDecoration(labelText: 'Cambiar Estado del Ticket'),
                    items: const [
                      DropdownMenuItem(value: 'abierto', child: Text('Abierto')),
                      DropdownMenuItem(value: 'en_proceso', child: Text('En Proceso')),
                      DropdownMenuItem(value: 'resuelto', child: Text('Cerrado / Resuelto')),
                    ],
                    onChanged: (v) => setModalState(() => estadoTicket = v!),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: nuevaNotaCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Agregar nueva respuesta o nota de seguimiento',
                      hintText: 'Escribe una actualización visible para el usuario...',
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            FilledButton(
              onPressed: () async {
                final nota = nuevaNotaCtrl.text.trim();
                final nuevoHistorial = List<Map<String, dynamic>>.from(historial);

                if (nota.isNotEmpty) {
                  nuevoHistorial.add({
                    'autor': 'admin',
                    'mensaje': nota,
                    'estado': estadoTicket,
                    'fecha': DateTime.now().toIso8601String(),
                  });
                } else if (estadoTicket != ticket['estado']) {
                  nuevoHistorial.add({
                    'autor': 'admin',
                    'mensaje': 'Estado actualizado a: ${estadoTicket.toUpperCase()}',
                    'estado': estadoTicket,
                    'fecha': DateTime.now().toIso8601String(),
                  });
                }

                await supabase.from('tickets_soporte').update({
                  'estado': estadoTicket,
                  'respuesta_admin': nota.isNotEmpty ? nota : ticket['respuesta_admin'],
                  'historial_seguimiento': nuevoHistorial,
                }).eq('id', ticket['id']);

                if (mounted) {
                  Navigator.pop(ctx);
                  _cargarTodo();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Seguimiento guardado'), backgroundColor: Colors.green),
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

  void _abrirCrearUsuarioStaff() {
    final formKey = GlobalKey<FormState>();
    final nombreCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final telCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    String rolSeleccionado = 'abogado';
    bool creando = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          title: const Text('Crear Usuario Administrador o Abogado'),
          content: SizedBox(
            width: 440,
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'abogado', label: Text('Abogado'), icon: Icon(Icons.gavel)),
                      ButtonSegment(value: 'admin', label: Text('Administrador'), icon: Icon(Icons.admin_panel_settings)),
                    ],
                    selected: {rolSeleccionado},
                    onSelectionChanged: (v) => setModalState(() => rolSeleccionado = v.first),
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: nombreCtrl,
                    decoration: const InputDecoration(labelText: 'Nombre Completo *'),
                    validator: (v) => v == null || v.trim().length < 3 ? 'Requerido' : null,
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(labelText: 'Correo Electrónico *'),
                    validator: FormValidators.validarEmail,
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: telCtrl,
                    keyboardType: TextInputType.phone,
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+\s\-()]'))],
                    decoration: const InputDecoration(labelText: 'Teléfono Móvil *'),
                    validator: FormValidators.validarTelefono,
                  ),
                  const SizedBox(height: 10),
                  CampoPasswordOjito(
                    controller: passCtrl,
                    labelText: 'Contraseña Inicial *',
                    helperText: FormValidators.leyendaPassword,
                    helperMaxLines: 2,
                    validator: FormValidators.validarPassword,
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: creando ? null : () => Navigator.pop(ctx), child: const Text('Cancelar')),
            FilledButton(
              onPressed: creando
                  ? null
                  : () async {
                      if (!formKey.currentState!.validate()) return;
                      setModalState(() => creando = true);
                      try {
                        final res = await supabase.functions.invoke(
                          'admin-gestion-usuarios',
                          body: {
                            'accion': 'crear_usuario',
                            'nombre_completo': nombreCtrl.text.trim(),
                            'email': emailCtrl.text.trim().toLowerCase(),
                            'telefono': telCtrl.text.trim().replaceAll(RegExp(r'[\s\-()]'), ''),
                            'password': passCtrl.text.trim(),
                            'rol': rolSeleccionado,
                          },
                        );

                        if (res.status != 200) {
                          throw Exception(res.data?['error'] ?? 'Error al crear usuario');
                        }

                        if (mounted) {
                          Navigator.pop(ctx);
                          _cargarTodo();
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Usuario ${rolSeleccionado.toUpperCase()} creado exitosamente.'),
                              backgroundColor: Colors.green,
                            ),
                          );
                        }
                      } catch (e) {
                        setModalState(() => creando = false);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
                          );
                        }
                      }
                    },
              child: Text(creando ? 'Creando...' : 'Crear Usuario'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando) return const Center(child: CircularProgressIndicator());

    return RefreshIndicator(
      onRefresh: _cargarTodo,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            color: Colors.blue.shade50,
            child: ListTile(
              leading: const CircleAvatar(
                backgroundColor: Color(0xFF1B365D),
                foregroundColor: Colors.white,
                child: Icon(Icons.mark_email_unread),
              ),
              title: const Text('Correo Receptor de Tickets de Ayuda', style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text(_emailSoporte),
              trailing: IconButton(icon: const Icon(Icons.edit), onPressed: _editarEmailSoporte),
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: ListTile(
              leading: const CircleAvatar(
                backgroundColor: Color(0xFFB48A3E),
                foregroundColor: Colors.white,
                child: Icon(Icons.forward_to_inbox),
              ),
              title: const Text('Seguimiento Cordial (Clientes sin Consultas)', style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: const Text('Enviar recordatorio neutro sobre preguntas gratuitas disponibles'),
              trailing: const Icon(Icons.chevron_right),
              onTap: _abrirPanelSeguimientoInactivos,
            ),
          ),

          const SizedBox(height: 16),
          const Text('Bandeja de Solicitudes de Ayuda', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
          const SizedBox(height: 8),
          if (_tickets.isEmpty)
            const Card(child: Padding(padding: EdgeInsets.all(16), child: Text('No hay tickets de soporte registrados.')))
          else
            ..._tickets.map((t) {
              final est = t['estado'] ?? 'abierto';
              Color colorChip = Colors.orange.shade100;
              if (est == 'en_proceso') colorChip = Colors.blue.shade100;
              if (est == 'resuelto') colorChip = Colors.green.shade100;

              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: Icon(
                    est == 'resuelto' ? Icons.check_circle : Icons.support_agent,
                    color: est == 'resuelto' ? Colors.green : (est == 'en_proceso' ? Colors.blue : Colors.orange),
                  ),
                  title: Text(t['asunto'], style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text('${t['perfiles']?['nombre_completo']} · ${t['mensaje']}', maxLines: 2, overflow: TextOverflow.ellipsis),
                  trailing: Chip(
                    label: Text(est == 'resuelto' ? 'CERRADO' : est.toString().toUpperCase(), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                    backgroundColor: colorChip,
                  ),
                  onTap: () => _gestionarTicket(t),
                ),
              );
            }),

          const Divider(height: 32),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Usuarios Administradores y Abogados', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
              FilledButton.icon(
                onPressed: _abrirCrearUsuarioStaff,
                icon: const Icon(Icons.person_add),
                label: const Text('Crear Usuario'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ..._usuariosStaff.map((u) => Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: const Icon(Icons.verified_user, color: Color(0xFF1B365D)),
                  title: Text(u['nombre_completo'], style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text('${u['email']} · ${u['telefono'] ?? 'Sin teléfono'}'),
                  trailing: Chip(label: Text(u['rol'].toString().toUpperCase(), style: const TextStyle(fontSize: 11))),
                ),
              )),
        ],
      ),
    );
  }
}

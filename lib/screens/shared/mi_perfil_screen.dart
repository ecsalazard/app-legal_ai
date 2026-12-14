import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../main.dart';
import '../../utils/form_helpers.dart';
import '../../config/app_theme.dart';

class MiPerfilWidget extends StatefulWidget {
  final bool mostrarOpcionesCliente;
  const MiPerfilWidget({super.key, this.mostrarOpcionesCliente = false});

  @override
  State<MiPerfilWidget> createState() => _MiPerfilWidgetState();
}

class _MiPerfilWidgetState extends State<MiPerfilWidget> {
  bool _cargando = true;
  bool _guardando = false;

  final _formPerfilKey = GlobalKey<FormState>();
  final _nombreCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _telefonoCtrl = TextEditingController();
  String _emailOriginal = '';
  String _rolActual = 'cliente';
  bool _notificacionesActivas = true;

  @override
  void initState() {
    super.initState();
    _cargarPerfil();
  }

  @override
  void dispose() {
    _nombreCtrl.dispose();
    _emailCtrl.dispose();
    _telefonoCtrl.dispose();
    super.dispose();
  }

  Future<void> _cargarPerfil() async {
    setState(() => _cargando = true);
    try {
      final userId = supabase.auth.currentUser!.id;
      final data = await supabase.from('perfiles').select().eq('id', userId).single();

      setState(() {
        _nombreCtrl.text = data['nombre_completo'] ?? '';
        _emailOriginal = data['email'] ?? '';
        _emailCtrl.text = _emailOriginal;
        _telefonoCtrl.text = data['telefono'] ?? '';
        _rolActual = data['rol'] ?? 'cliente';
        _notificacionesActivas = data['notificaciones_activas'] ?? true;
        _cargando = false;
      });
    } catch (e) {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _guardarDatosPerfil() async {
    if (!_formPerfilKey.currentState!.validate()) return;
    setState(() => _guardando = true);
    try {
      final userId = supabase.auth.currentUser!.id;
      final nuevoEmail = _emailCtrl.text.trim().toLowerCase();
      final telefonoLimpio = _telefonoCtrl.text.trim().replaceAll(RegExp(r'[\s\-()]'), '');

      if (nuevoEmail != _emailOriginal.toLowerCase()) {
        final res = await supabase.functions.invoke(
          'admin-gestion-usuarios',
          body: {
            'accion': 'actualizar_email',
            'user_id': userId,
            'nuevo_email': nuevoEmail,
          },
        );
        if (res.status != 200) {
          throw Exception(res.data?['error'] ?? 'No se pudo actualizar el correo');
        }
        _emailOriginal = nuevoEmail;
      }

      await supabase.from('perfiles').update({
        'nombre_completo': _nombreCtrl.text.trim(),
        'telefono': telefonoLimpio,
        'notificaciones_activas': _notificacionesActivas,
        'actualizado_en': DateTime.now().toIso8601String(),
      }).eq('id', userId);

      if (_rolActual == 'abogado') {
        await supabase.from('abogados').update({
          'nombre_completo': _nombreCtrl.text.trim(),
          'telefono': telefonoLimpio,
        }).eq('usuario_id', userId);
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Datos de cuenta actualizados correctamente'), backgroundColor: Colors.green),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al actualizar: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  void _abrirCambioClave() {
    final formKey = GlobalKey<FormState>();
    final nuevaClaveCtrl = TextEditingController();
    final confirmarClaveCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cambiar Contraseña'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CampoPasswordOjito(
                controller: nuevaClaveCtrl,
                labelText: 'Nueva Contraseña',
                maxLength: 64,
                helperText: FormValidators.leyendaPassword,
                helperMaxLines: 2,
                validator: FormValidators.validarPassword,
              ),
              const SizedBox(height: 12),
              CampoPasswordOjito(
                controller: confirmarClaveCtrl,
                labelText: 'Confirmar Contraseña',
                validator: (v) => v != nuevaClaveCtrl.text ? 'Las contraseñas no coinciden' : null,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              try {
                await supabase.auth.updateUser(UserAttributes(password: nuevaClaveCtrl.text.trim()));
                if (mounted) {
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Contraseña actualizada exitosamente'), backgroundColor: Colors.green),
                  );
                }
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Error al cambiar clave: $e'), backgroundColor: Colors.red),
                  );
                }
              }
            },
            child: const Text('Actualizar Clave'),
          ),
        ],
      ),
    );
  }

  void _abrirFormularioSoporte() {
    final formKey = GlobalKey<FormState>();
    final asuntoCtrl = TextEditingController();
    final mensajeCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nueva Solicitud de Ayuda'),
        content: SizedBox(
          width: 440,
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  '¿Tuviste algún inconveniente con tus consultas, pagos o citas? Envíanos un mensaje y nuestro equipo te responderá a la brevedad.',
                  style: TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: asuntoCtrl,
                  decoration: const InputDecoration(labelText: 'Asunto *', prefixIcon: Icon(Icons.subject)),
                  validator: (v) => v == null || v.trim().length < 4 ? 'Ingresa un asunto breve' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: mensajeCtrl,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'Describe tu eventualidad *',
                    alignLabelWithHint: true,
                  ),
                  validator: (v) => v == null || v.trim().length < 10 ? 'Detalla un poco más tu solicitud' : null,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton.icon(
            icon: const Icon(Icons.send),
            label: const Text('Enviar a Soporte'),
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              try {
                await supabase.from('tickets_soporte').insert({
                  'usuario_id': supabase.auth.currentUser!.id,
                  'asunto': asuntoCtrl.text.trim(),
                  'mensaje': mensajeCtrl.text.trim(),
                });

                try {
                  await supabase.functions.invoke(
                    'enviar-notificacion-email',
                    body: {
                      'tipo': 'ticket_soporte',
                      'usuario_email': _emailOriginal,
                      'usuario_nombre': _nombreCtrl.text.trim(),
                      'asunto': asuntoCtrl.text.trim(),
                      'mensaje': mensajeCtrl.text.trim(),
                    },
                  );
                } catch (_) {}

                if (mounted) {
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Solicitud enviada a soporte. Puedes ver su avance en "Mis Tickets de Ayuda".'),
                      backgroundColor: Colors.green,
                    ),
                  );
                }
              } catch (e) {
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
    );
  }

  /// Diálogo para que el Cliente o Abogado agregue una respuesta a su ticket abierto
  Future<void> _responderTicketUsuario(Map<String, dynamic> ticket, VoidCallback onActualizado) async {
    final respCtrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Responder en "${ticket['asunto']}"'),
        content: SizedBox(
          width: 420,
          child: TextField(
            controller: respCtrl,
            maxLines: 3,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Escribe tu comentario para soporte *',
              hintText: 'Ej: Ya intenté de nuevo y adjunto los detalles...',
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton.icon(
            icon: const Icon(Icons.send),
            label: const Text('Enviar Comentario'),
            onPressed: () async {
              final texto = respCtrl.text.trim();
              if (texto.isEmpty) return;

              final historialActual = List<Map<String, dynamic>>.from(ticket['historial_seguimiento'] ?? []);
              historialActual.add({
                'autor': 'usuario',
                'mensaje': texto,
                'fecha': DateTime.now().toIso8601String(),
              });

              await supabase.from('tickets_soporte').update({
                'historial_seguimiento': historialActual,
                'estado': 'abierto', // Vuelve a 'abierto' para que el Admin vea que hay una nueva respuesta
              }).eq('id', ticket['id']);

              if (ctx.mounted) Navigator.pop(ctx);
              onActualizado();
            },
          ),
        ],
      ),
    );
  }

  Future<void> _verMisTickets() async {
    final userId = supabase.auth.currentUser!.id;
    List<Map<String, dynamic>> misTickets = List<Map<String, dynamic>>.from(
      await supabase
          .from('tickets_soporte')
          .select()
          .eq('usuario_id', userId)
          .order('creado_en', ascending: false),
    );

    if (!mounted) return;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          Future<void> recargarTickets() async {
            final res = await supabase
                .from('tickets_soporte')
                .select()
                .eq('usuario_id', userId)
                .order('creado_en', ascending: false);
            setModalState(() {
              misTickets = List<Map<String, dynamic>>.from(res);
            });
          }

          return AlertDialog(
            title: const Text('Mis Tickets de Ayuda'),
            content: SizedBox(
              width: 520,
              height: 440,
              child: misTickets.isEmpty
                  ? const Center(child: Text('Aún no has enviado solicitudes de soporte.'))
                  : ListView.builder(
                      itemCount: misTickets.length,
                      itemBuilder: (context, idx) {
                        final t = misTickets[idx];
                        final est = t['estado'] ?? 'abierto';
                        final estaCerrado = est == 'resuelto';
                        final historial = List<dynamic>.from(t['historial_seguimiento'] ?? []);
                        final respAdminSimple = t['respuesta_admin']?.toString() ?? '';

                        return Card(
                          margin: const EdgeInsets.only(bottom: 12),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        t['asunto'],
                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                      ),
                                    ),
                                    Chip(
                                      label: Text(
                                        estaCerrado ? 'CERRADO' : est.toString().toUpperCase(),
                                        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold),
                                      ),
                                      backgroundColor: estaCerrado
                                          ? Colors.green.shade100
                                          : (est == 'en_proceso' ? Colors.blue.shade100 : Colors.orange.shade100),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(t['mensaje'], style: TextStyle(color: Colors.grey.shade800)),

                                if (historial.isNotEmpty || respAdminSimple.isNotEmpty) ...[
                                  const Divider(height: 20),
                                  const Text(
                                    'Historial de Seguimiento:',
                                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                                  ),
                                  const SizedBox(height: 6),
                                  if (historial.isEmpty && respAdminSimple.isNotEmpty)
                                    Text(
                                      '🛡️ Soporte: $respAdminSimple',
                                      style: const TextStyle(fontSize: 13, color: Color(0xFF1B365D)),
                                    )
                                  else
                                    ...historial.map((h) {
                                      final esAdmin = h['autor'] == 'admin';
                                      return Container(
                                        width: double.infinity,
                                        margin: const EdgeInsets.only(bottom: 6),
                                        padding: const EdgeInsets.all(8),
                                        decoration: BoxDecoration(
                                          color: esAdmin ? Colors.blue.shade50 : Colors.grey.shade100,
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                          '${esAdmin ? "🛡️ Soporte" : "👤 Tú"}: ${h['mensaje']}',
                                          style: TextStyle(
                                            fontSize: 13,
                                            color: esAdmin ? AppColors.primario : Colors.black87,
                                          ),
                                        ),
                                      );
                                    }),
                                ],

                                if (!estaCerrado) ...[
                                  const SizedBox(height: 10),
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: OutlinedButton.icon(
                                      icon: const Icon(Icons.reply, size: 16),
                                      label: const Text('Responder / Agregar Nota'),
                                      onPressed: () => _responderTicketUsuario(t, () async {
                                        await recargarTickets();
                                        if (mounted) {
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            const SnackBar(
                                              content: Text('Comentario enviado a soporte'),
                                              backgroundColor: Colors.green,
                                            ),
                                          );
                                        }
                                      }),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
            actions: [
              FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cerrar')),
            ],
          );
        },
      ),
    );
  }

  void _mostrarDocumentoLegal(String titulo, String contenido) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(titulo),
        content: SizedBox(
          width: 500,
          child: SingleChildScrollView(child: Text(contenido, style: const TextStyle(height: 1.5))),
        ),
        actions: [
          FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Entendido')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando) return const Center(child: CircularProgressIndicator());

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Form(
                    key: _formPerfilKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('Datos de mi Cuenta', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                            Chip(label: Text(_rolActual.toUpperCase(), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold))),
                          ],
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _nombreCtrl,
                          decoration: const InputDecoration(labelText: 'Nombre Completo', prefixIcon: Icon(Icons.person)),
                          validator: (v) => v == null || v.trim().length < 3 ? 'Ingresa tu nombre' : null,
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _emailCtrl,
                          keyboardType: TextInputType.emailAddress,
                          decoration: const InputDecoration(labelText: 'Correo Electrónico', prefixIcon: Icon(Icons.email)),
                          validator: FormValidators.validarEmail,
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _telefonoCtrl,
                          keyboardType: TextInputType.phone,
                          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+\s\-()]'))],
                          decoration: const InputDecoration(labelText: 'Teléfono Móvil', prefixIcon: Icon(Icons.phone_android)),
                          validator: FormValidators.validarTelefono,
                        ),
                        const SizedBox(height: 12),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Notificaciones por correo y alertas'),
                          value: _notificacionesActivas,
                          onChanged: (val) => setState(() => _notificacionesActivas = val),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: _guardando ? null : _guardarDatosPerfil,
                                icon: const Icon(Icons.save),
                                label: const Text('Guardar Cambios'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            OutlinedButton.icon(
                              onPressed: _abrirCambioClave,
                              icon: const Icon(Icons.key),
                              label: const Text('Cambiar Clave'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (widget.mostrarOpcionesCliente) ...[
                const SizedBox(height: 16),
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.support_agent, color: Color(0xFF1B365D)),
                        title: const Text('Solicitar Ayuda a Soporte'),
                        subtitle: const Text('Reportar un problema o contactar a administración'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: _abrirFormularioSoporte,
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.history, color: Color(0xFF1B365D)),
                        title: const Text('Mis Tickets de Ayuda (Seguimiento)'),
                        subtitle: const Text('Ver estado, respuestas y comentar en tus solicitudes'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: _verMisTickets,
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.gavel_outlined),
                        title: const Text('Términos y Condiciones de Uso'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () async {
                          final res = await supabase
                              .from('configuracion_app')
                              .select('valor')
                              .eq('clave', 'terminos_condiciones')
                              .maybeSingle();
                          if (context.mounted) {
                            _mostrarDocumentoLegal(
                              'Términos y Condiciones',
                              res?['valor'] ??
                                  '1. Naturaleza del Servicio: Las respuestas generadas por el asistente de Inteligencia Artificial tienen carácter exclusivamente orientativo sobre legislación venezolana.',
                            );
                          }
                        },
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.privacy_tip_outlined),
                        title: const Text('Política de Privacidad y Confidencialidad'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () async {
                          final res = await supabase
                              .from('configuracion_app')
                              .select('valor')
                              .eq('clave', 'politica_privacidad')
                              .maybeSingle();
                          if (context.mounted) {
                            _mostrarDocumentoLegal(
                              'Política de Privacidad',
                              res?['valor'] ??
                                  'Tus datos personales y el contenido de tus consultas legales se almacenan bajo cifrado y políticas de acceso estricto (Row-Level Security).',
                            );
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

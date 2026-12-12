import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../main.dart';
import '../../utils/form_helpers.dart';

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

      // 1. Si cambió el correo electrónico, actualizarlo vía Edge Function para sincronizar Auth + Perfiles + Abogados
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

      // 2. Actualizar nombre, teléfono y notificaciones
      await supabase.from('perfiles').update({
        'nombre_completo': _nombreCtrl.text.trim(),
        'telefono': telefonoLimpio,
        'notificaciones_activas': _notificacionesActivas,
        'actualizado_en': DateTime.now().toIso8601String(),
      }).eq('id', userId);

      // Si es abogado, sincronizar también teléfono en su ficha profesional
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
              TextFormField(
                controller: nuevaClaveCtrl,
                obscureText: true,
                maxLength: 64,
                decoration: const InputDecoration(
                  labelText: 'Nueva Contraseña',
                  prefixIcon: Icon(Icons.lock),
                  helperText: FormValidators.leyendaPassword,
                  helperMaxLines: 2,
                ),
                validator: FormValidators.validarPassword,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: confirmarClaveCtrl,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Confirmar Contraseña', prefixIcon: Icon(Icons.lock_outline)),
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
        title: const Text('Ayuda y Soporte Técnico'),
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

                // Enviar notificación por correo vía Resend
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
                      content: Text('Solicitud enviada a soporte. Te contactaremos pronto.'),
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
                        title: const Text('Ayuda y Soporte Técnico'),
                        subtitle: const Text('Reportar un problema o contactar a administración'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: _abrirFormularioSoporte,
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
                              res?['valor'] ?? 'Texto en actualización.',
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
                              res?['valor'] ?? 'Texto en actualización.',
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

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../main.dart';
import '../../utils/form_helpers.dart';

class ClientPerfilTab extends StatefulWidget {
  const ClientPerfilTab({super.key});

  @override
  State<ClientPerfilTab> createState() => _ClientPerfilTabState();
}

class _ClientPerfilTabState extends State<ClientPerfilTab> {
  bool _cargando = true;
  bool _guardando = false;

  final _formPerfilKey = GlobalKey<FormState>();
  final _nombreCtrl = TextEditingController();
  final _telefonoCtrl = TextEditingController();
  String _email = '';
  bool _notificacionesActivas = true;

  @override
  void initState() {
    super.initState();
    _cargarPerfil();
  }

  @override
  void dispose() {
    _nombreCtrl.dispose();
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
        _telefonoCtrl.text = data['telefono'] ?? '';
        _email = data['email'] ?? '';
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
      await supabase.from('perfiles').update({
        'nombre_completo': _nombreCtrl.text.trim(),
        'telefono': _telefonoCtrl.text.trim().replaceAll(RegExp(r'[\s\-()]'), ''),
        'notificaciones_activas': _notificacionesActivas,
        'actualizado_en': DateTime.now().toIso8601String(),
      }).eq('id', supabase.auth.currentUser!.id);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Datos de cuenta actualizados'), backgroundColor: Colors.green),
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
                  '¿Tuviste algún inconveniente con tus consultas, pagos o citas? Envíanos un mensaje y nuestro equipo de soporte te responderá a la brevedad.',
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
                if (mounted) {
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Solicitud enviada a soporte. Te contactaremos por correo.'),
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
              // Tarjeta de Datos de la Cuenta
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Form(
                    key: _formPerfilKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Datos de mi Cuenta', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 14),
                        TextFormField(
                          initialValue: _email,
                          readOnly: true,
                          decoration: const InputDecoration(
                            labelText: 'Correo Electrónico (No editable)',
                            prefixIcon: Icon(Icons.email),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _nombreCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Nombre Completo',
                            prefixIcon: Icon(Icons.person),
                          ),
                          validator: (v) => v == null || v.trim().length < 3 ? 'Ingresa tu nombre' : null,
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _telefonoCtrl,
                          keyboardType: TextInputType.phone,
                          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+\s\-()]'))],
                          decoration: const InputDecoration(
                            labelText: 'Teléfono Móvil',
                            prefixIcon: Icon(Icons.phone_android),
                          ),
                          validator: FormValidators.validarTelefono,
                        ),
                        const SizedBox(height: 12),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Notificaciones por correo y alertas'),
                          subtitle: const Text('Recibir avisos de validación de pagos y recordatorios de citas'),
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
              const SizedBox(height: 16),

              // Tarjeta de Legales y Soporte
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
                      onTap: () => _mostrarDocumentoLegal(
                        'Términos y Condiciones',
                        '1. Naturaleza del Servicio: Las respuestas generadas por el asistente de Inteligencia Artificial tienen carácter exclusivamente orientativo sobre legislación venezolana y no sustituyen el dictamen formal de un abogado.\n\n'
                        '2. Consultas Gratuitas: Cada proceso legal abierto otorga hasta 5 interacciones gratuitas con el asistente IA.\n\n'
                        '3. Asesoría Especializada (1 Hora): La contratación de 1 hora de consulta remota con un abogado colegiado se realiza bajo la tarifa vigente de la categoría seleccionada. Cualquier representación judicial o trámite posterior será acordado directamente entre el cliente y el abogado.',
                      ),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.privacy_tip_outlined),
                      title: const Text('Política de Privacidad y Confidencialidad'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _mostrarDocumentoLegal(
                        'Política de Privacidad',
                        '1. Protección de Datos: Tus datos personales (nombre, correo y teléfono) y el contenido de tus consultas legales se almacenan bajo cifrado y políticas de acceso estricto (Row-Level Security).\n\n'
                        '2. Confidencialidad: El historial de tus 5 preguntas previas únicamente será compartido con el abogado especialista que tú selecciones al agendar tu sesión de asesoría.',
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

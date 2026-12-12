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
          .select('*, perfiles(nombre_completo, email, telefono)')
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
              helperText: 'Aquí llegarán las notificaciones cuando un cliente envíe ayuda.',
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
    String estadoTicket = ticket['estado'] ?? 'abierto';
    final respCtrl = TextEditingController(text: ticket['respuesta_admin'] ?? '');

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          title: Text('Ticket · ${ticket['asunto']}'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('De: ${ticket['perfiles']?['nombre_completo']} (${ticket['perfiles']?['email']})'),
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(8)),
                    child: Text(ticket['mensaje'] ?? ''),
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String>(
                    value: estadoTicket,
                    decoration: const InputDecoration(labelText: 'Estado del Ticket'),
                    items: const [
                      DropdownMenuItem(value: 'abierto', child: Text('Abierto')),
                      DropdownMenuItem(value: 'en_proceso', child: Text('En Proceso')),
                      DropdownMenuItem(value: 'resuelto', child: Text('Resuelto / Cerrado')),
                    ],
                    onChanged: (v) => setModalState(() => estadoTicket = v!),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: respCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(labelText: 'Respuesta o seguimiento para el usuario'),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            FilledButton(
              onPressed: () async {
                await supabase.from('tickets_soporte').update({
                  'estado': estadoTicket,
                  'respuesta_admin': respCtrl.text.trim(),
                }).eq('id', ticket['id']);

                if (mounted) {
                  Navigator.pop(ctx);
                  _cargarTodo();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Ticket actualizado'), backgroundColor: Colors.green),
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
                  TextFormField(
                    controller: passCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Contraseña Inicial *',
                      helperText: FormValidators.leyendaPassword,
                      helperMaxLines: 2,
                    ),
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
          // Configuración correo receptor de tickets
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
          const SizedBox(height: 16),

          // Bandeja de Tickets de Soporte
          const Text('Bandeja de Solicitudes de Ayuda', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
          const SizedBox(height: 8),
          if (_tickets.isEmpty)
            const Card(child: Padding(padding: EdgeInsets.all(16), child: Text('No hay tickets de soporte registrados.')))
          else
            ..._tickets.map((t) {
              final est = t['estado'] ?? 'abierto';
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: Icon(
                    est == 'resuelto' ? Icons.check_circle : Icons.support_agent,
                    color: est == 'resuelto' ? Colors.green : Colors.orange,
                  ),
                  title: Text(t['asunto'], style: const TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: Text('${t['perfiles']?['nombre_completo']} · ${t['mensaje']}', maxLines: 2, overflow: TextOverflow.ellipsis),
                  trailing: Chip(label: Text(est.toString().toUpperCase(), style: const TextStyle(fontSize: 11))),
                  onTap: () => _gestionarTicket(t),
                ),
              );
            }),

          const Divider(height: 32),

          // Gestión de Usuarios Admin y Abogados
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

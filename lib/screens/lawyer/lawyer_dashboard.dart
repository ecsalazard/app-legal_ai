import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../main.dart';
import '../../config/app_theme.dart';
import '../shared/mi_perfil_screen.dart';
import 'lawyer_expedientes_tab.dart';
import 'lawyer_plantillas_tab.dart';

class LawyerDashboard extends StatefulWidget {
  const LawyerDashboard({super.key});

  @override
  State<LawyerDashboard> createState() => _LawyerDashboardState();
}

class _LawyerDashboardState extends State<LawyerDashboard> {
  bool _cargando = true;
  int _indiceActual = 0;
  Map<String, dynamic>? _perfilAbogado;
  List<Map<String, dynamic>> _citas = [];

  @override
  void initState() {
    super.initState();
    _cargarPortalAbogado();
  }

  Future<void> _cargarPortalAbogado() async {
    setState(() => _cargando = true);
    try {
      final userId = supabase.auth.currentUser!.id;

      final abgRes = await supabase
          .from('abogados')
          .select('*, categorias_asesoria(nombre_mostrar)')
          .eq('usuario_id', userId)
          .maybeSingle();

      if (abgRes == null) {
        setState(() {
          _perfilAbogado = null;
          _citas = [];
          _cargando = false;
        });
        return;
      }

      final citasRes = await supabase
          .from('citas')
          .select('*, perfiles!citas_cliente_id_fkey(nombre_completo, email, telefono), casos_legales(titulo, ramas_derecho(nombre))')
          .eq('abogado_id', abgRes['id'])
          .order('fecha', ascending: true)
          .order('hora_inicio', ascending: true);

      setState(() {
        _perfilAbogado = abgRes;
        _citas = List<Map<String, dynamic>>.from(citasRes);
        _cargando = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _cargando = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al cargar tus citas: $e')),
        );
      }
    }
  }

  void _abrirMiPerfilAbogado() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(
            title: const Text('Mi Perfil Profesional'),
            backgroundColor: AppColors.secundario,
            foregroundColor: Colors.white,
          ),
          body: const MiPerfilWidget(mostrarOpcionesCliente: true),
        ),
      ),
    ).then((_) => _cargarPortalAbogado());
  }

  void _verResumenIA(Map<String, dynamic> cita) {
    final historial = cita['resumen_preguntas_ia'] as List? ?? [];
    final clienteNombre = cita['perfiles']?['nombre_completo'] ?? 'Cliente';
    final casoTitulo = cita['casos_legales']?['titulo'] ?? 'Consulta Legal';

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Historial Previo con IA', style: TextStyle(fontSize: 18)),
            Text(
              '$clienteNombre · $casoTitulo',
              style: TextStyle(fontSize: 13, color: Colors.grey.shade700, fontWeight: FontWeight.normal),
            ),
          ],
        ),
        content: SizedBox(
          width: 560,
          height: 420,
          child: historial.isEmpty
              ? const Center(
                  child: Text(
                    'Esta sesión fue contratada directamente sin preguntas previas al asistente IA.',
                    textAlign: TextAlign.center,
                  ),
                )
              : ListView.builder(
                  itemCount: historial.length,
                  itemBuilder: (context, idx) {
                    final msg = historial[idx];
                    final esCliente = msg['emisor'] == 'usuario';
                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: esCliente ? Colors.blue.shade50 : Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: esCliente ? Colors.blue.shade200 : Colors.grey.shade300,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            esCliente ? '👤 Pregunta del Cliente:' : '⚖️ Orientación Previa IA:',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                              color: esCliente ? AppColors.primario : Colors.black87,
                            ),
                          ),
                          const SizedBox(height: 4),
                          SelectableText(msg['contenido'] ?? '', style: const TextStyle(height: 1.4)),
                        ],
                      ),
                    );
                  },
                ),
        ),
        actions: [
          FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cerrar')),
        ],
      ),
    );
  }

  Future<void> _marcarComoCompletada(String citaId) async {
    try {
      await supabase.from('citas').update({'estado': 'completada'}).eq('id', citaId);
      _cargarPortalAbogado();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Asesoría marcada como completada'), backgroundColor: Colors.green),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red));
      }
    }
  }

  void _abrirCancelarCita(Map<String, dynamic> cita) {
    final List<String> razonesAbogado = [
      'Audiencia o diligencia judicial imprevista',
      'Falla eléctrica o de conectividad en la zona',
      'Emergencia médica o personal',
      'Reprogramación acordada previamente con el cliente',
      'Otro motivo',
    ];
    String razonElegida = razonesAbogado.first;
    final notaCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          title: const Text('Cancelar / Solicitar Reprogramación'),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Se notificará al cliente en su panel para que seleccione un nuevo bloque disponible de tu agenda sin costo adicional.',
                  style: TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  value: razonElegida,
                  isExpanded: true,
                  items: razonesAbogado.map((r) => DropdownMenuItem(value: r, child: Text(r))).toList(),
                  onChanged: (v) => setModalState(() => razonElegida = v!),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: notaCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Detalle adicional para el cliente (Opcional)'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Volver')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.orange.shade800),
              onPressed: () async {
                final motivo = notaCtrl.text.trim().isEmpty ? razonElegida : '$razonElegida — ${notaCtrl.text.trim()}';

                await supabase.from('citas').update({
                  'estado': 'cancelada',
                  'motivo_cancelacion': motivo,
                  'reprogramada_por': 'abogado',
                }).eq('id', cita['id']);

                if (cita['disponibilidad_id'] != null) {
                  await supabase
                      .from('disponibilidad_abogados')
                      .update({'reservado': false})
                      .eq('id', cita['disponibilidad_id']);
                }

                if (mounted) {
                  Navigator.pop(ctx);
                  _cargarPortalAbogado();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Cita cancelada. El cliente fue notificado para elegir un nuevo horario.'),
                      backgroundColor: Colors.orange,
                    ),
                  );
                }
              },
              child: const Text('Confirmar Cancelación'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _construirTabCitas() {
    return RefreshIndicator(
      onRefresh: _cargarPortalAbogado,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            color: AppColors.secundario.withValues(alpha: 0.08),
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: AppColors.secundario,
                foregroundColor: Colors.white,
                child: const Icon(Icons.gavel),
              ),
              title: Text(
                '${_perfilAbogado!['nombre_completo']} · Inpre: ${_perfilAbogado!['numero_inpre'] ?? 'N/A'}',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(
                '${_perfilAbogado!['categorias_asesoria']?['nombre_mostrar'] ?? ''} · Tarifa: \$${_perfilAbogado!['tarifa_personalizada']} USD/h · ⭐ ${_perfilAbogado!['valoracion']}',
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text('Mis Citas Asignadas', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          if (_citas.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(24.0),
                child: Center(
                  child: Text('Aún no tienes citas agendadas por clientes.'),
                ),
              ),
            )
          else
            ..._citas.map((cita) {
              final cliente = cita['perfiles'] ?? {};
              final caso = cita['casos_legales'] ?? {};
              final estado = cita['estado'] as String;
              final esProgramada = estado == 'programada';
              final meetUrl = cita['enlace_meet'] as String? ?? '';
              final inicio = cita['hora_inicio'].toString().substring(0, 5);
              final fin = cita['hora_fin'].toString().substring(0, 5);

              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '📅 ${cita['fecha']} · $inicio - $fin',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                            ),
                          ),
                          Chip(
                            label: Text(
                              estado.toUpperCase(),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: esProgramada
                                    ? Colors.green.shade900
                                    : (estado == 'cancelada' ? Colors.red.shade900 : Colors.grey.shade800),
                              ),
                            ),
                            backgroundColor: esProgramada
                                ? Colors.green.shade100
                                : (estado == 'cancelada' ? Colors.red.shade100 : Colors.grey.shade200),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text('👤 Cliente: ${cliente['nombre_completo'] ?? 'N/A'}'),
                      Text('📧 ${cliente['email'] ?? 'N/A'}  |  📱 ${cliente['telefono'] ?? 'N/A'}'),
                      const SizedBox(height: 4),
                      Text(
                        '📂 Caso: ${caso['titulo'] ?? 'Consulta'} (${caso['ramas_derecho']?['nombre'] ?? 'General'})',
                        style: const TextStyle(fontWeight: FontWeight.w500),
                      ),
                      if (cita['motivo_cancelacion'] != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Motivo cancelación: ${cita['motivo_cancelacion']}',
                          style: const TextStyle(color: Colors.red, fontSize: 13),
                        ),
                      ],
                      const Divider(height: 20),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            icon: const Icon(Icons.history_edu),
                            label: const Text('Ver 5 Preguntas Previas IA'),
                            onPressed: () => _verResumenIA(cita),
                          ),
                          if (esProgramada && meetUrl.isNotEmpty)
                            FilledButton.icon(
                              icon: const Icon(Icons.video_call),
                              label: const Text('Copiar Link Google Meet'),
                              onPressed: () {
                                Clipboard.setData(ClipboardData(text: meetUrl));
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text('Enlace Meet copiado: $meetUrl')),
                                );
                              },
                            ),
                          if (esProgramada) ...[
                            TextButton.icon(
                              icon: const Icon(Icons.check_circle_outline, color: Colors.green),
                              label: const Text('Marcar Completada', style: TextStyle(color: Colors.green)),
                              onPressed: () => _marcarComoCompletada(cita['id']),
                            ),
                            TextButton.icon(
                              icon: const Icon(Icons.event_busy, color: Colors.orange),
                              label: const Text('Cancelar / Reprogramar', style: TextStyle(color: Colors.orange)),
                              onPressed: () => _abrirCancelarCita(cita),
                            ),
                          ],
                        ],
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

  @override
  Widget build(BuildContext context) {
    if (_cargando) return const Scaffold(body: Center(child: CircularProgressIndicator()));

    return Scaffold(
      appBar: AppBar(
        title: Text(_perfilAbogado != null ? 'Portal · ${_perfilAbogado!['nombre_completo']}' : 'Portal del Abogado'),
        backgroundColor: AppColors.secundario,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Actualizar',
            onPressed: _cargarPortalAbogado,
          ),
          IconButton(
            icon: const Icon(Icons.account_circle),
            tooltip: 'Editar Mi Perfil',
            onPressed: _abrirMiPerfilAbogado,
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Cerrar sesión',
            onPressed: () => supabase.auth.signOut(),
          ),
        ],
      ),
      body: _perfilAbogado == null
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24.0),
                child: Text(
                  'Tu cuenta de usuario aún no está vinculada a una ficha profesional.\nSolicita al administrador que registre tu correo electrónico en el catálogo de abogados.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16),
                ),
              ),
            )
          : IndexedStack(
              index: _indiceActual,
              children: [
                _construirTabCitas(),
                LawyerExpedientesTab(abogadoId: _perfilAbogado!['id']),
                LawyerPlantillasTab(perfilAbogado: _perfilAbogado!),
              ],
            ),
      bottomNavigationBar: _perfilAbogado == null
          ? null
          : NavigationBar(
              selectedIndex: _indiceActual,
              onDestinationSelected: (idx) => setState(() => _indiceActual = idx),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.video_call_outlined),
                  selectedIcon: Icon(Icons.video_call),
                  label: 'Mis Citas',
                ),
                NavigationDestination(
                  icon: Icon(Icons.folder_shared_outlined),
                  selectedIcon: Icon(Icons.folder_shared),
                  label: 'Expedientes',
                ),
                NavigationDestination(
                  icon: Icon(Icons.description_outlined),
                  selectedIcon: Icon(Icons.description),
                  label: 'Plantillas',
                ),
              ],
            ),
    );
  }
}

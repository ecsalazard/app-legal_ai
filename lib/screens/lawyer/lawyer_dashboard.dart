import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../config/app_theme.dart';
import '../../main.dart';
import '../shared/mi_perfil_screen.dart';
import 'lawyer_expedientes_tab.dart';
import 'lawyer_plantillas_tab.dart';
import 'lawyer_suscripcion_banco_web_tab.dart';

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
      final user = supabase.auth.currentUser!;

      // Verificar si ya aceptó los términos para abogados
      final perfilData = await supabase
          .from('perfiles')
          .select('acepto_terminos_abogado')
          .eq('id', user.id)
          .maybeSingle();

      if (perfilData != null && perfilData['acepto_terminos_abogado'] != true && mounted) {
        final cfgTerm = await supabase
            .from('configuracion_app')
            .select('valor')
            .eq('clave', 'terminos_condiciones_abogados')
            .maybeSingle();

        final textoTerminos = cfgTerm?['valor']?.toString() ??
            'Acepto los términos y condiciones profesionales de colaboración en Iurix.';

        if (!mounted) return;
        final acepto = await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (ctx) => AlertDialog(
            title: const Text('Términos y Condiciones · Abogados'),
            content: SizedBox(
              width: 520,
              height: 320,
              child: SingleChildScrollView(
                child: Text(textoTerminos, style: const TextStyle(height: 1.5, fontSize: 13.5)),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () async {
                  Navigator.pop(ctx, false);
                  await supabase.auth.signOut();
                },
                child: const Text('Rechazar y Salir'),
              ),
              FilledButton.icon(
                icon: const Icon(Icons.check_circle),
                label: const Text('Aceptar y Continuar'),
                onPressed: () => Navigator.pop(ctx, true),
              ),
            ],
          ),
        );

        if (acepto == true) {
          await supabase.from('perfiles').update({
            'acepto_terminos_abogado': true,
            'fecha_acepto_terminos_abogado': DateTime.now().toIso8601String(),
          }).eq('id', user.id);
        } else {
          return;
        }
      }

      Map<String, dynamic>? abogadoRes = await supabase
          .from('abogados')
          .select('*, ramas_derecho!abogados_rama_id_fkey(nombre), categorias_asesoria(nombre_mostrar)')
          .eq('usuario_id', user.id)
          .maybeSingle();

      if (abogadoRes == null && user.email != null) {
        abogadoRes = await supabase
            .from('abogados')
            .select('*, ramas_derecho!abogados_rama_id_fkey(nombre), categorias_asesoria(nombre_mostrar)')
            .eq('email', user.email!)
            .maybeSingle();
      }

      List<Map<String, dynamic>> listaCitas = [];
      if (abogadoRes != null) {
        final resCitas = await supabase
            .from('citas')
            .select('*, perfiles!citas_cliente_id_fkey(nombre_completo, email, telefono), casos_legales(titulo, notas_abogado)')
            .eq('abogado_id', abogadoRes['id'])
            .order('fecha', ascending: true)
            .order('hora_inicio', ascending: true);
        listaCitas = List<Map<String, dynamic>>.from(resCitas);
      }

      setState(() {
        _perfilAbogado = abogadoRes;
        _citas = listaCitas;
        _cargando = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _cargando = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error al cargar portal: $e')));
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
          body: const MiPerfilWidget(mostrarOpcionesCliente: false),
        ),
      ),
    ).then((_) => _cargarPortalAbogado());
  }

  Future<void> _cancelarCitaConMotivo(Map<String, dynamic> cita) async {
    final motivoCtrl = TextEditingController();
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancelar / Solicitar Reprogramación'),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'El cliente podrá elegir otro horario disponible sin pagar nuevamente. Indica el motivo:',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: motivoCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Motivo de la cancelación *',
                  hintText: 'Ej. Audiencia en tribunal reprogramada...',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Volver')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.orange.shade800),
            onPressed: () {
              if (motivoCtrl.text.trim().length < 5) return;
              Navigator.pop(ctx, true);
            },
            child: const Text('Confirmar Cancelación'),
          ),
        ],
      ),
    );

    if (confirmar == true) {
      await supabase.from('citas').update({
        'estado': 'cancelada',
        'motivo_cancelacion': motivoCtrl.text.trim(),
      }).eq('id', cita['id']);

      if (cita['disponibilidad_id'] != null) {
        await supabase
            .from('disponibilidad_abogados')
            .update({'reservado': false})
            .eq('id', cita['disponibilidad_id']);
      }

      _cargarPortalAbogado();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Cita cancelada. El cliente fue habilitado para reprogramar.'), backgroundColor: Colors.orange),
        );
      }
    }
  }

  Future<void> _marcarCitaCompletada(Map<String, dynamic> cita) async {
    await supabase.from('citas').update({'estado': 'completada'}).eq('id', cita['id']);
    _cargarPortalAbogado();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sesión marcada como completada.'), backgroundColor: Colors.green),
      );
    }
  }

  Widget _construirTabCitas() {
    return RefreshIndicator(
      onRefresh: _cargarPortalAbogado,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            color: AppColors.secundario.withValues(alpha: 0.12),
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: AppColors.secundario,
                foregroundColor: Colors.white,
                child: const Icon(Icons.gavel),
              ),
              title: Text(_perfilAbogado!['nombre_completo'], style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text(
                '${_perfilAbogado!['ramas_derecho']?['nombre'] ?? ''} · ${_perfilAbogado!['categorias_asesoria']?['nombre_mostrar'] ?? ''}\nInpre: ${_perfilAbogado!['numero_inpre'] ?? 'N/A'} · 📍 ${_perfilAbogado!['estado_venezuela'] ?? 'Distrito Capital'}',
              ),
              isThreeLine: true,
            ),
          ),
          const SizedBox(height: 16),
          const Text('Mis Citas Asignadas', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          if (_citas.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: Text('Aún no tienes citas programadas.')),
              ),
            )
          else
            ..._citas.map((cita) {
              final cliente = cita['perfiles'] ?? {};
              final caso = cita['casos_legales'] ?? {};
              final estado = cita['estado'] ?? 'programada';
              final esProgramada = estado == 'programada';
              final inicio = cita['hora_inicio'].toString().substring(0, 5);
              final fin = cita['hora_fin'].toString().substring(0, 5);
              final meetUrl = cita['enlace_meet']?.toString() ?? '';

              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Cliente: ${cliente['nombre_completo'] ?? 'Cliente'}',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                            ),
                          ),
                          Chip(
                            label: Text(estado.toString().toUpperCase(), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                          ),
                        ],
                      ),
                      Text('📅 ${cita['fecha']} · ⏰ $inicio - $fin'),
                      Text('📁 ${caso['titulo'] ?? 'Asesoría Legal'}'),
                      if (esProgramada) ...[
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            if (meetUrl.isNotEmpty)
                              FilledButton.icon(
                                icon: const Icon(Icons.copy, size: 16),
                                label: const Text('Copiar Meet'),
                                onPressed: () {
                                  Clipboard.setData(ClipboardData(text: meetUrl));
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('Enlace Meet copiado')),
                                  );
                                },
                              ),
                            OutlinedButton.icon(
                              icon: const Icon(Icons.check_circle, size: 16, color: Colors.green),
                              label: const Text('Completar'),
                              onPressed: () => _marcarCitaCompletada(cita),
                            ),
                            OutlinedButton.icon(
                              icon: const Icon(Icons.event_busy, size: 16, color: Colors.orange),
                              label: const Text('Cancelar'),
                              onPressed: () => _cancelarCitaConMotivo(cita),
                            ),
                          ],
                        ),
                      ],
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

    final bool estaAprobado = _perfilAbogado != null &&
        _perfilAbogado!['activo'] == true &&
        _perfilAbogado!['estado_verificacion'] == 'aprobado';

    return Theme(
      data: Theme.of(context).copyWith(
        colorScheme: Theme.of(context).colorScheme.copyWith(
              primary: AppColors.secundario,
              secondaryContainer: AppColors.secundario.withValues(alpha: 0.2),
            ),
      ),
      child: Scaffold(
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
              icon: const Icon(Icons.account_circle, size: 28),
              tooltip: 'Mi Perfil Profesional',
              onPressed: _abrirMiPerfilAbogado,
            ),
          ],
        ),
        body: _perfilAbogado == null
            ? const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'Tu cuenta de usuario aún no está vinculada a una ficha profesional.\nSolicita al administrador que registre tu correo electrónico en el catálogo de abogados.',
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            : !estaAprobado
                ? (kIsWeb
                    ? LawyerSuscripcionBancoWebTab(
                        perfilAbogado: _perfilAbogado!,
                        onActualizado: _cargarPortalAbogado,
                      )
                    : const Center(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: Text(
                            'Tu perfil profesional aún está pendiente de verificación y activación.\nPor favor ingresa a nuestro portal web para completar la carga de tus recaudos PDF, datos bancarios y suscripción.',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ))
                : IndexedStack(
                    index: _indiceActual,
                    children: [
                      _construirTabCitas(),
                      LawyerExpedientesTab(abogadoId: _perfilAbogado!['id']),
                      LawyerPlantillasTab(perfilAbogado: _perfilAbogado!),
                      if (kIsWeb)
                        LawyerSuscripcionBancoWebTab(
                          perfilAbogado: _perfilAbogado!,
                          onActualizado: _cargarPortalAbogado,
                        ),
                    ],
                  ),
        bottomNavigationBar: !estaAprobado
            ? null
            : NavigationBar(
                selectedIndex: _indiceActual,
                onDestinationSelected: (idx) => setState(() => _indiceActual = idx),
                destinations: [
                  const NavigationDestination(
                    icon: Icon(Icons.video_call_outlined),
                    selectedIcon: Icon(Icons.video_call),
                    label: 'Mis Citas',
                  ),
                  const NavigationDestination(
                    icon: Icon(Icons.folder_shared_outlined),
                    selectedIcon: Icon(Icons.folder_shared),
                    label: 'Expedientes',
                  ),
                  const NavigationDestination(
                    icon: Icon(Icons.description_outlined),
                    selectedIcon: Icon(Icons.description),
                    label: 'Plantillas',
                  ),
                  if (kIsWeb)
                    const NavigationDestination(
                      icon: Icon(Icons.account_balance_outlined),
                      selectedIcon: Icon(Icons.account_balance),
                      label: 'Suscripción',
                    ),
                ],
              ),
      ),
    );
  }
}

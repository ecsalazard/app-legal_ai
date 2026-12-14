import 'package:flutter/material.dart';
import '../../main.dart';
import '../../utils/form_helpers.dart';
import '../../config/app_theme.dart';

class AdminDisponibilidadTab extends StatefulWidget {
  const AdminDisponibilidadTab({super.key});

  @override
  State<AdminDisponibilidadTab> createState() => _AdminDisponibilidadTabState();
}

class _AdminDisponibilidadTabState extends State<AdminDisponibilidadTab> {
  bool _cargando = true;
  bool _vistaCalendario = true; // Alternar entre Calendario Mensual Global y Lista
  DateTime _mesActual = DateTime(DateTime.now().year, DateTime.now().month, 1);
  DateTime _diaSeleccionado = DateTime.now();

  List<Map<String, dynamic>> _abogados = [];
  List<Map<String, dynamic>> _horarios = [];
  String? _abogadoSeleccionadoId;

  @override
  void initState() {
    super.initState();
    _cargarAbogados();
  }

  Future<void> _cargarAbogados() async {
    setState(() => _cargando = true);
    final res = await supabase
        .from('abogados')
        .select('id, nombre_completo')
        .eq('activo', true)
        .order('nombre_completo');
    final lista = List<Map<String, dynamic>>.from(res);
    setState(() {
      _abogados = lista;
      if (lista.isNotEmpty) {
        _abogadoSeleccionadoId = lista.first['id'];
      }
      _cargando = false;
    });
    if (_abogadoSeleccionadoId != null) {
      _cargarHorarios(_abogadoSeleccionadoId!);
    }
  }

  Future<void> _cargarHorarios(String abogadoId) async {
    final primerDiaMes = DateTime(_mesActual.year, _mesActual.month, 1).toIso8601String().split('T').first;
    final res = await supabase
        .from('disponibilidad_abogados')
        .select()
        .eq('abogado_id', abogadoId)
        .gte('fecha', primerDiaMes)
        .order('fecha', ascending: true)
        .order('hora_inicio', ascending: true);

    setState(() {
      _horarios = List<Map<String, dynamic>>.from(res);
    });
  }

  void _abrirGeneradorHorarios({required bool esMasivo}) {
    if (_abogadoSeleccionadoId == null) return;

    DateTime fechaInicio = _diaSeleccionado.isBefore(DateTime.now())
        ? DateTime.now().add(const Duration(days: 1))
        : _diaSeleccionado;
    DateTime fechaFin = fechaInicio.add(const Duration(days: 6));
    Set<int> diasSemanaSeleccionados = {1, 2, 3, 4, 5};
    final List<int> horasCatalogo = [8, 9, 10, 11, 13, 14, 15, 16, 17, 18];
    Set<int> horasSeleccionadas = {9, 10, 14, 15};

    const nombresDias = {1: 'Lun', 2: 'Mar', 3: 'Mié', 4: 'Jue', 5: 'Vie', 6: 'Sáb', 7: 'Dom'};

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          title: Text(esMasivo ? 'Cargar Horarios por Lote' : 'Cargar Horarios (1 Día)'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!esMasivo) ...[
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.calendar_today, color: Color(0xFF1B365D)),
                      title: const Text('Fecha seleccionada'),
                      subtitle: Text(
                        fechaInicio.toIso8601String().split('T').first,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      trailing: OutlinedButton(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: fechaInicio,
                            firstDate: DateTime.now(),
                            lastDate: DateTime.now().add(const Duration(days: 180)),
                          );
                          if (picked != null) setModalState(() => fechaInicio = picked);
                        },
                        child: const Text('Cambiar'),
                      ),
                    ),
                  ] else ...[
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.date_range),
                            label: Text('Desde: ${fechaInicio.toIso8601String().split('T').first}'),
                            onPressed: () async {
                              final picked = await showDatePicker(
                                context: context,
                                initialDate: fechaInicio,
                                firstDate: DateTime.now(),
                                lastDate: DateTime.now().add(const Duration(days: 180)),
                              );
                              if (picked != null) {
                                setModalState(() {
                                  fechaInicio = picked;
                                  if (fechaFin.isBefore(fechaInicio)) fechaFin = fechaInicio;
                                });
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.date_range),
                            label: Text('Hasta: ${fechaFin.toIso8601String().split('T').first}'),
                            onPressed: () async {
                              final picked = await showDatePicker(
                                context: context,
                                initialDate: fechaFin,
                                firstDate: fechaInicio,
                                lastDate: DateTime.now().add(const Duration(days: 180)),
                              );
                              if (picked != null) setModalState(() => fechaFin = picked);
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    const Text('Días de la semana a aplicar:', style: TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      children: nombresDias.entries.map((entry) {
                        return FilterChip(
                          label: Text(entry.value),
                          selected: diasSemanaSeleccionados.contains(entry.key),
                          onSelected: (sel) {
                            setModalState(() {
                              sel
                                  ? diasSemanaSeleccionados.add(entry.key)
                                  : diasSemanaSeleccionados.remove(entry.key);
                            });
                          },
                        );
                      }).toList(),
                    ),
                  ],
                  const SizedBox(height: 16),
                  const Text('Selecciona bloques de 1 hora:', style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: horasCatalogo.map((hora) {
                      final seleccionado = horasSeleccionadas.contains(hora);
                      final etiqueta = '${hora.toString().padLeft(2, '0')}:00 - ${(hora + 1).toString().padLeft(2, '0')}:00';
                      return FilterChip(
                        label: Text(etiqueta),
                        selected: seleccionado,
                        onSelected: (sel) {
                          setModalState(() {
                            sel ? horasSeleccionadas.add(hora) : horasSeleccionadas.remove(hora);
                          });
                        },
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            FilledButton.icon(
              icon: const Icon(Icons.save),
              label: const Text('Generar Horarios'),
              onPressed: () async {
                if (horasSeleccionadas.isEmpty || (esMasivo && diasSemanaSeleccionados.isEmpty)) return;

                final List<Map<String, dynamic>> filas = [];
                final DateTime limite = esMasivo ? fechaFin : fechaInicio;

                for (DateTime dia = fechaInicio; !dia.isAfter(limite); dia = dia.add(const Duration(days: 1))) {
                  if (!esMasivo || diasSemanaSeleccionados.contains(dia.weekday)) {
                    final fechaStr = dia.toIso8601String().split('T').first;
                    for (final h in horasSeleccionadas) {
                      filas.add({
                        'abogado_id': _abogadoSeleccionadoId,
                        'fecha': fechaStr,
                        'hora_inicio': '${h.toString().padLeft(2, '0')}:00:00',
                        'hora_fin': '${((h + 1) % 24).toString().padLeft(2, '0')}:00:00',
                        'creado_por': supabase.auth.currentUser?.id,
                      });
                    }
                  }
                }

                try {
                  await supabase
                      .from('disponibilidad_abogados')
                      .upsert(filas, onConflict: 'abogado_id,fecha,hora_inicio', ignoreDuplicates: true);

                  if (mounted) {
                    Navigator.pop(ctx);
                    _cargarHorarios(_abogadoSeleccionadoId!);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('${filas.length} bloques procesados.'), backgroundColor: Colors.green),
                    );
                  }
                } catch (e) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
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

  Future<void> _eliminarHorario(String id) async {
    await supabase.from('disponibilidad_abogados').delete().eq('id', id);
    if (_abogadoSeleccionadoId != null) _cargarHorarios(_abogadoSeleccionadoId!);
  }

  Widget _construirCalendarioMensual(Map<String, List<Map<String, dynamic>>> horariosPorFecha) {
    const nombresMeses = [
      '', 'Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio',
      'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre'
    ];
    final diasEnMes = DateUtils.getDaysInMonth(_mesActual.year, _mesActual.month);
    final primerDiaSemana = DateTime(_mesActual.year, _mesActual.month, 1).weekday; // 1=Lun .. 7=Dom
    final diaSeleccionadoStr = _diaSeleccionado.toIso8601String().split('T').first;
    final bloquesDelDia = horariosPorFecha[diaSeleccionadoStr] ?? [];

    return Column(
      children: [
        // Cabecera de navegación de mes
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton(
              icon: const Icon(Icons.chevron_left),
              onPressed: () {
                setState(() {
                  _mesActual = DateTime(_mesActual.year, _mesActual.month - 1, 1);
                });
                if (_abogadoSeleccionadoId != null) _cargarHorarios(_abogadoSeleccionadoId!);
              },
            ),
            Text(
              '${nombresMeses[_mesActual.month]} ${_mesActual.year}',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            IconButton(
              icon: const Icon(Icons.chevron_right),
              onPressed: () {
                setState(() {
                  _mesActual = DateTime(_mesActual.year, _mesActual.month + 1, 1);
                });
                if (_abogadoSeleccionadoId != null) _cargarHorarios(_abogadoSeleccionadoId!);
              },
            ),
          ],
        ),
        // Encabezados Lun - Dom
        const Row(
          children: [
            Expanded(child: Center(child: Text('Lun', style: TextStyle(fontWeight: FontWeight.bold)))),
            Expanded(child: Center(child: Text('Mar', style: TextStyle(fontWeight: FontWeight.bold)))),
            Expanded(child: Center(child: Text('Mié', style: TextStyle(fontWeight: FontWeight.bold)))),
            Expanded(child: Center(child: Text('Jue', style: TextStyle(fontWeight: FontWeight.bold)))),
            Expanded(child: Center(child: Text('Vie', style: TextStyle(fontWeight: FontWeight.bold)))),
            Expanded(child: Center(child: Text('Sáb', style: TextStyle(fontWeight: FontWeight.bold)))),
            Expanded(child: Center(child: Text('Dom', style: TextStyle(fontWeight: FontWeight.bold)))),
          ],
        ),
        const SizedBox(height: 6),
        // Cuadrícula del mes
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            childAspectRatio: 1.35,
            mainAxisSpacing: 4,
            crossAxisSpacing: 4,
          ),
          itemCount: (primerDiaSemana - 1) + diasEnMes,
          itemBuilder: (context, index) {
            if (index < primerDiaSemana - 1) return const SizedBox.shrink();
            final diaNum = index - (primerDiaSemana - 1) + 1;
            final fechaCelda = DateTime(_mesActual.year, _mesActual.month, diaNum);
            final fechaStr = fechaCelda.toIso8601String().split('T').first;
            final bloques = horariosPorFecha[fechaStr] ?? [];
            final esSeleccionado = fechaStr == diaSeleccionadoStr;

            return InkWell(
              onTap: () => setState(() => _diaSeleccionado = fechaCelda),
              borderRadius: BorderRadius.circular(8),
              child: Container(
                decoration: BoxDecoration(
                  color: esSeleccionado
                      ? AppColors.primario
                      : (bloques.isNotEmpty ? Colors.green.shade50 : Colors.grey.shade100),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: bloques.isNotEmpty ? Colors.green : Colors.grey.shade300,
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '$diaNum',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: esSeleccionado ? Colors.white : Colors.black87,
                      ),
                    ),
                    if (bloques.isNotEmpty)
                      Text(
                        '${bloques.length}h',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: esSeleccionado ? Colors.amber : Colors.green.shade800,
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
        const Divider(height: 24),
        // Detalle de bloques del día seleccionado
        Align(
          alignment: Alignment.centerLeft,
          child: Text(
            'Horarios del día $diaSeleccionadoStr (${bloquesDelDia.length} bloques):',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
        ),
        const SizedBox(height: 8),
        if (bloquesDelDia.isEmpty)
          const Padding(
            padding: EdgeInsets.all(16.0),
            child: Text('No hay horarios cargados para este día. Haz clic en "Un Día Específico" para agregar.'),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: bloquesDelDia.map((h) {
              final reservado = h['reservado'] as bool;
              final inicio = h['hora_inicio'].toString().substring(0, 5);
              final fin = h['hora_fin'].toString().substring(0, 5);
              return InputChip(
                avatar: Icon(reservado ? Icons.lock : Icons.access_time, size: 16, color: reservado ? Colors.red : Colors.green),
                label: Text('$inicio - $fin'),
                backgroundColor: reservado ? Colors.red.shade50 : Colors.green.shade50,
                onDeleted: reservado ? null : () => _eliminarHorario(h['id']),
                deleteButtonTooltipMessage: 'Eliminar bloque',
              );
            }).toList(),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando) return const Center(child: CircularProgressIndicator());
    if (_abogados.isEmpty) {
      return const Center(child: Text('Primero registra y activa al menos un abogado en la pestaña "Abogados".'));
    }

    final Map<String, List<Map<String, dynamic>>> horariosPorFecha = {};
    for (final h in _horarios) {
      final f = h['fecha'].toString();
      horariosPorFecha.putIfAbsent(f, () => []).add(h);
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        children: [
          SelectorTeclado<String>(
            label: 'Seleccionar Abogado',
            icon: Icons.person_search,
            value: _abogadoSeleccionadoId,
            items: _abogados.map((a) {
              return DropdownMenuItem<String>(value: a['id'], child: Text(a['nombre_completo']));
            }).toList(),
            onChanged: (val) {
              setState(() => _abogadoSeleccionadoId = val);
              if (val != null) _cargarHorarios(val);
            },
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => _abrirGeneradorHorarios(esMasivo: true),
                  icon: const Icon(Icons.date_range),
                  label: const Text('Varios Días (Lote)'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _abrirGeneradorHorarios(esMasivo: false),
                  icon: const Icon(Icons.today),
                  label: const Text('Un Día Específico'),
                ),
              ),
              const SizedBox(width: 8),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: true, icon: Icon(Icons.calendar_view_month), tooltip: 'Vista Mes'),
                  ButtonSegment(value: false, icon: Icon(Icons.view_list), tooltip: 'Vista Lista'),
                ],
                selected: {_vistaCalendario},
                onSelectionChanged: (v) => setState(() => _vistaCalendario = v.first),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (_vistaCalendario)
            _construirCalendarioMensual(horariosPorFecha)
          else if (horariosPorFecha.isEmpty)
            const Center(child: Text('Este abogado no tiene horarios futuros cargados.'))
          else
            ...horariosPorFecha.entries.map((entry) {
              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: Padding(
                  padding: const EdgeInsets.all(12.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Fecha: ${entry.key}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                      const Divider(),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: entry.value.map((h) {
                          final reservado = h['reservado'] as bool;
                          final inicio = h['hora_inicio'].toString().substring(0, 5);
                          final fin = h['hora_fin'].toString().substring(0, 5);
                          return InputChip(
                            avatar: Icon(reservado ? Icons.lock : Icons.access_time, size: 16, color: reservado ? Colors.red : Colors.green),
                            label: Text('$inicio - $fin'),
                            backgroundColor: reservado ? Colors.red.shade50 : Colors.green.shade50,
                            onDeleted: reservado ? null : () => _eliminarHorario(h['id']),
                            deleteButtonTooltipMessage: 'Eliminar bloque',
                          );
                        }).toList(),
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

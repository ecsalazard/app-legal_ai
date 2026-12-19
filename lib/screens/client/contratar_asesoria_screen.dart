import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../main.dart';
import '../../utils/form_helpers.dart';
import '../../config/app_theme.dart';

class ContratarAsesoriaScreen extends StatefulWidget {
  final String casoId;
  final String? ramaIdFiltro;
  final Map<String, dynamic>? abogadoPreseleccionado;

  const ContratarAsesoriaScreen({
    super.key,
    required this.casoId,
    this.ramaIdFiltro,
    this.abogadoPreseleccionado,
  });

  @override
  State<ContratarAsesoriaScreen> createState() => _ContratarAsesoriaScreenState();
}

class _ContratarAsesoriaScreenState extends State<ContratarAsesoriaScreen> {
  bool _cargando = true;
  bool _enviandoPago = false;

  List<Map<String, dynamic>> _categorias = [];
  List<Map<String, dynamic>> _abogados = [];
  List<Map<String, dynamic>> _horariosDisponibles = [];

  // Configuración dinámica de métodos de pago
  Map<String, String> _configPagos = {};
  List<String> _metodosHabilitados = [];

  String? _categoriaSeleccionadaId;
  Map<String, dynamic>? _abogadoSeleccionado;
  String _estadoFiltro = 'todos';

  // Control del Calendario Mensual Compacto
  DateTime _mesCalendario = DateTime(DateTime.now().year, DateTime.now().month, 1);
  String? _fechaSeleccionadaStr;
  Map<String, dynamic>? _horarioSeleccionado;

  // Formulario de Pago
  final _formPagoKey = GlobalKey<FormState>();
  String _metodoPago = 'pago_movil';
  String _tipoDocumento = 'V-';
  String _bancoSeleccionado = '0134 - Banesco';

  final _titularCtrl = TextEditingController();
  final _documentoCtrl = TextEditingController();
  final _telefonoCtrl = TextEditingController();
  final _referenciaCtrl = TextEditingController();

  static const List<String> _bancosVenezuela = [
    '0102 - Banco de Venezuela',
    '0104 - Banco Venezolano de Crédito',
    '0105 - Banco Mercantil',
    '0108 - BBVA Provincial',
    '0114 - Bancaribe',
    '0115 - Banco Exterior',
    '0128 - Banco Caroní',
    '0134 - Banesco',
    '0137 - Banco Sofitasa',
    '0138 - Banco Plaza',
    '0146 - Bangente',
    '0151 - BFC Banco Fondo Común',
    '0156 - 100% Banco',
    '0157 - DelSur Banco Universal',
    '0163 - Banco del Tesoro',
    '0166 - Banco Agrícola de Venezuela',
    '0168 - Bancrecer',
    '0169 - R4 Banco Microfinanciero (Mi Banco)',
    '0171 - Banco Activo',
    '0172 - Bancamiga',
    '0173 - Banco Internacional de Desarrollo',
    '0174 - Banplus',
    '0175 - Banco Digital de los Trabajadores (Bicentenario)',
    '0177 - BANFANB',
    '0178 - N58 Banco Digital',
    '0191 - Banco Nacional de Crédito (BNC)',
  ];

  @override
  void initState() {
    super.initState();
    _cargarCatalogoYConfig();
  }

  @override
  void dispose() {
    _titularCtrl.dispose();
    _documentoCtrl.dispose();
    _telefonoCtrl.dispose();
    _referenciaCtrl.dispose();
    super.dispose();
  }

  Future<void> _cargarCatalogoYConfig() async {
    setState(() => _cargando = true);
    try {
      final resCats = await supabase
          .from('categorias_asesoria')
          .select()
          .eq('activa', true)
          .order('precio_minimo', ascending: true);

      final resAbogados = await supabase
          .from('abogados')
          .select('*, abogado_ramas(rama_id, ramas_derecho(id, nombre)), categorias_asesoria(id, nombre_mostrar)')
          .eq('activo', true)
          .order('valoracion', ascending: false);

      final resConfig = await supabase.from('configuracion_app').select();
      final Map<String, String> cfg = {};
      for (final item in (resConfig as List)) {
        cfg[item['clave']] = item['valor'].toString();
      }

      final List<String> activos = [];
      if ((cfg['metodo_pago_movil_activo'] ?? 'true') == 'true') activos.add('pago_movil');
      if ((cfg['metodo_transferencia_activo'] ?? 'true') == 'true') activos.add('transferencia_nacional');
      if ((cfg['metodo_zelle_activo'] ?? 'true') == 'true') activos.add('zelle');

      List<Map<String, dynamic>> listaAbogados = List<Map<String, dynamic>>.from(resAbogados);

      if (widget.ramaIdFiltro != null && widget.abogadoPreseleccionado == null) {
        final filtrados = listaAbogados.where((a) {
          final ramasAbg = (a['abogado_ramas'] as List? ?? []);
          return ramasAbg.any((r) => r['rama_id'] == widget.ramaIdFiltro);
        }).toList();
        if (filtrados.isNotEmpty) {
          listaAbogados = filtrados;
        }
      }

      setState(() {
        _categorias = List<Map<String, dynamic>>.from(resCats);
        _abogados = listaAbogados;
        _configPagos = cfg;
        _metodosHabilitados = activos;
        if (activos.isNotEmpty) _metodoPago = activos.first;
        if (widget.abogadoPreseleccionado != null) {
          _abogadoSeleccionado = widget.abogadoPreseleccionado;
          _categoriaSeleccionadaId = widget.abogadoPreseleccionado!['categoria_id'];
        }
        _cargando = false;
      });

      if (_abogadoSeleccionado != null) {
        await _cargarHorariosAbogado(_abogadoSeleccionado!['id']);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _cargando = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  Future<void> _cargarHorariosAbogado(String abogadoId) async {
    final hoy = DateTime.now().toIso8601String().split('T').first;
    final res = await supabase
        .from('disponibilidad_abogados')
        .select()
        .eq('abogado_id', abogadoId)
        .eq('reservado', false)
        .gte('fecha', hoy)
        .order('fecha', ascending: true)
        .order('hora_inicio', ascending: true);

    final lista = List<Map<String, dynamic>>.from(res);
    setState(() {
      _horariosDisponibles = lista;
      _horarioSeleccionado = null;
      if (lista.isNotEmpty) {
        _fechaSeleccionadaStr = lista.first['fecha'].toString();
        final primeraFecha = DateTime.parse(_fechaSeleccionadaStr!);
        _mesCalendario = DateTime(primeraFecha.year, primeraFecha.month, 1);
      } else {
        _fechaSeleccionadaStr = null;
      }
    });
  }

  Future<void> _enviarReportePago() async {
    if (!_formPagoKey.currentState!.validate()) return;
    if (_abogadoSeleccionado == null || _horarioSeleccionado == null) return;

    setState(() => _enviandoPago = true);
    try {
      final userId = supabase.auth.currentUser!.id;
      final monto = _abogadoSeleccionado!['tarifa_personalizada'];

      await supabase
          .from('disponibilidad_abogados')
          .update({'reservado': true})
          .eq('id', _horarioSeleccionado!['id']);

      await supabase.from('pagos').insert({
        'caso_id': widget.casoId,
        'cliente_id': userId,
        'abogado_id': _abogadoSeleccionado!['id'],
        'disponibilidad_id': _horarioSeleccionado!['id'],
        'categoria_id': _abogadoSeleccionado!['categoria_id'],
        'metodo': _metodoPago,
        'monto_usd': monto,
        'titular_nombre': _titularCtrl.text.trim(),
        'documento_identidad': '$_tipoDocumento${_documentoCtrl.text.trim()}',
        'telefono_emisor': _metodoPago == 'zelle'
            ? null
            : _telefonoCtrl.text.trim().replaceAll(RegExp(r'[\s\-()]'), ''),
        'banco_origen': _metodoPago == 'zelle' ? 'Zelle' : _bancoSeleccionado,
        'numero_referencia': _referenciaCtrl.text.trim(),
        'estado': 'pendiente_validacion',
      });

      await supabase.from('casos_legales').update({
        'estado': 'pendiente_pago',
        'categoria_seleccionada_id': _abogadoSeleccionado!['categoria_id'],
        'actualizado_en': DateTime.now().toIso8601String(),
      }).eq('id', widget.casoId);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('¡Pago reportado! Tu horario quedó apartado mientras validamos la referencia.'),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al reportar pago: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _enviandoPago = false);
    }
  }

  Widget _construirCalendarioCliente() {
    if (_horariosDisponibles.isEmpty) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Text('Este abogado no tiene bloques horarios disponibles en este momento. Selecciona otro especialista.'),
        ),
      );
    }

    // Agrupar bloques libres por fecha
    final Map<String, List<Map<String, dynamic>>> porFecha = {};
    for (final h in _horariosDisponibles) {
      porFecha.putIfAbsent(h['fecha'].toString(), () => []).add(h);
    }

    const nombresMeses = [
      '', 'Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio',
      'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre'
    ];
    final diasEnMes = DateUtils.getDaysInMonth(_mesCalendario.year, _mesCalendario.month);
    final primerDiaSemana = DateTime(_mesCalendario.year, _mesCalendario.month, 1).weekday;
    final horasDelDia = _fechaSeleccionadaStr != null ? (porFecha[_fechaSeleccionadaStr!] ?? []) : [];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Cabecera del Mes
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  icon: const Icon(Icons.chevron_left),
                  onPressed: () {
                    setState(() {
                      _mesCalendario = DateTime(_mesCalendario.year, _mesCalendario.month - 1, 1);
                    });
                  },
                ),
                Text(
                  '${nombresMeses[_mesCalendario.month]} ${_mesCalendario.year}',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                IconButton(
                  icon: const Icon(Icons.chevron_right),
                  onPressed: () {
                    setState(() {
                      _mesCalendario = DateTime(_mesCalendario.year, _mesCalendario.month + 1, 1);
                    });
                  },
                ),
              ],
            ),
            const Row(
              children: [
                Expanded(child: Center(child: Text('Lun', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)))),
                Expanded(child: Center(child: Text('Mar', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)))),
                Expanded(child: Center(child: Text('Mié', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)))),
                Expanded(child: Center(child: Text('Jue', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)))),
                Expanded(child: Center(child: Text('Vie', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)))),
                Expanded(child: Center(child: Text('Sáb', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)))),
                Expanded(child: Center(child: Text('Dom', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)))),
              ],
            ),
            const SizedBox(height: 6),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 7,
                childAspectRatio: 1.5,
                mainAxisSpacing: 4,
                crossAxisSpacing: 4,
              ),
              itemCount: (primerDiaSemana - 1) + diasEnMes,
              itemBuilder: (context, index) {
                if (index < primerDiaSemana - 1) return const SizedBox.shrink();
                final diaNum = index - (primerDiaSemana - 1) + 1;
                final fechaCelda = DateTime(_mesCalendario.year, _mesCalendario.month, diaNum);
                final fechaStr = fechaCelda.toIso8601String().split('T').first;
                final tieneCupos = porFecha.containsKey(fechaStr);
                final esSeleccionado = fechaStr == _fechaSeleccionadaStr;

                return InkWell(
                  onTap: tieneCupos
                      ? () {
                          setState(() {
                            _fechaSeleccionadaStr = fechaStr;
                            _horarioSeleccionado = null;
                          });
                        }
                      : null,
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    decoration: BoxDecoration(
                      color: esSeleccionado
                          ? AppColors.primario
                          : (tieneCupos ? Colors.green.shade50 : Colors.grey.shade100),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: tieneCupos ? Colors.green : Colors.grey.shade200,
                      ),
                    ),
                    child: Center(
                      child: Text(
                        '$diaNum',
                        style: TextStyle(
                          fontWeight: tieneCupos ? FontWeight.bold : FontWeight.normal,
                          color: esSeleccionado
                              ? Colors.white
                              : (tieneCupos ? Colors.green.shade900 : Colors.grey.shade400),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Container(width: 12, height: 12, decoration: BoxDecoration(color: Colors.green.shade50, border: Border.all(color: Colors.green), borderRadius: BorderRadius.circular(3))),
                const SizedBox(width: 6),
                const Text('Días disponibles', style: TextStyle(fontSize: 12)),
                const SizedBox(width: 16),
                Container(width: 12, height: 12, decoration: BoxDecoration(color: Colors.grey.shade100, border: Border.all(color: Colors.grey.shade300), borderRadius: BorderRadius.circular(3))),
                const SizedBox(width: 6),
                const Text('No disponible', style: TextStyle(fontSize: 12, color: Colors.grey)),
              ],
            ),
            if (_fechaSeleccionadaStr != null && horasDelDia.isNotEmpty) ...[
              const Divider(height: 24),
              Text(
                'Horas disponibles para el $_fechaSeleccionadaStr:',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: horasDelDia.map((h) {
                  final elegido = _horarioSeleccionado?['id'] == h['id'];
                  final inicio = h['hora_inicio'].toString().substring(0, 5);
                  final fin = h['hora_fin'].toString().substring(0, 5);
                  return ChoiceChip(
                    avatar: Icon(Icons.access_time, size: 16, color: elegido ? Colors.white : Colors.green),
                    label: Text('$inicio - $fin'),
                    selected: elegido,
                    onSelected: (_) => setState(() => _horarioSeleccionado = h),
                  );
                }).toList(),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando) return const Scaffold(body: Center(child: CircularProgressIndicator()));

    final abogadosFiltrados = _abogados.where((a) {
      if (_categoriaSeleccionadaId != null && a['categoria_id'] != _categoriaSeleccionadaId) {
        return false;
      }
      if (_estadoFiltro != 'todos') {
        final estAbg = (a['estado_venezuela'] ?? 'Distrito Capital').toString();
        if (estAbg != _estadoFiltro) return false;
      }
      return true;
    }).toList();


    return Scaffold(
      appBar: AppBar(
        title: const Text('Agendar Asesoría Especializada (1h)'),
        backgroundColor: AppColors.primario,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // PASO 1: CATEGORÍAS (En Wrap ordenado para ver las 3 completas) Y ABOGADOS
                const Text('1. Selecciona Categoría y Abogado Especialista', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                const SizedBox(height: 10),
                if (widget.abogadoPreseleccionado == null) ...[
                SelectorTeclado<String>(
                label: 'Filtrar abogados por Estado',
                icon: Icons.location_on_outlined,
                value: _estadoFiltro,
                items: [
                  const DropdownMenuItem(value: 'todos', child: Text('Todos los estados de Venezuela')),
                  ...FormValidators.estadosVenezuela.map(
                    (est) => DropdownMenuItem<String>(value: est, child: Text(est)),
                  ),
                ],
                onChanged: (val) => setState(() {
                  _estadoFiltro = val ?? 'todos';
                  _abogadoSeleccionado = null;
                  _horariosDisponibles = [];
                }),
              ),
              const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      ChoiceChip(
                        label: const Text('Todos', style: TextStyle(fontSize: 13)),
                        selected: _categoriaSeleccionadaId == null,
                        onSelected: (_) => setState(() => _categoriaSeleccionadaId = null),
                      ),
                      ..._categorias.map((cat) {
                        final esFija = cat['tipo_tarifa'] == 'fija';
                        final precioTxt = esFija
                            ? '\$${cat['tarifa_fija']}'
                            : '\$${cat['precio_minimo']} - \$${cat['precio_maximo']}';
                        final nombreCorto = cat['nombre_mostrar']
                            .toString()
                            .replaceFirst(RegExp(r'^Asesoría\s+', caseSensitive: false), '');
                        return ChoiceChip(
                          label: Text('$nombreCorto ($precioTxt)', style: const TextStyle(fontSize: 13)),
                          selected: _categoriaSeleccionadaId == cat['id'],
                          onSelected: (_) => setState(() => _categoriaSeleccionadaId = cat['id']),
                        );
                      }),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],

                if (abogadosFiltrados.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('No hay abogados activos en esta categoría actualmente. Prueba seleccionando otro nivel.'),
                    ),
                  )
                else
                  ...abogadosFiltrados.map((abg) {
                    final seleccionado = _abogadoSeleccionado?['id'] == abg['id'];
                    return Card(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(
                          color: seleccionado ? AppColors.primario : Colors.grey.shade300,
                          width: seleccionado ? 2 : 1,
                        ),
                      ),
                      color: seleccionado ? Colors.blue.shade50.withValues(alpha: 0.4) : null,
                      margin: const EdgeInsets.only(bottom: 10),
                      child: ListTile(
                        contentPadding: const EdgeInsets.all(14),
                        leading: CircleAvatar(
                          backgroundColor: AppColors.primario,
                          foregroundColor: Colors.white,
                          child: Text(abg['nombre_completo'].toString().substring(0, 1).toUpperCase()),
                        ),
                        title: Text(abg['nombre_completo'], style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('⭐ ${abg['valoracion']} · ${abg['anos_experiencia']} años exp. · ${abg['categorias_asesoria']?['nombre_mostrar'] ?? ''} · 📍 ${abg['estado_venezuela'] ?? 'Distrito Capital'}'),
                            const SizedBox(height: 4),
                            Text(abg['especialidad_descripcion'], maxLines: 2, overflow: TextOverflow.ellipsis),
                          ],
                        ),
                        trailing: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              '\$${abg['tarifa_personalizada']}',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.green),
                            ),
                            const Text('1 hora', style: TextStyle(fontSize: 11)),
                          ],
                        ),
                        onTap: () {
                          setState(() => _abogadoSeleccionado = abg);
                          _cargarHorariosAbogado(abg['id']);
                        },
                      ),
                    );
                  }),

                // PASO 2: CALENDARIO MENSUAL COMPACTO
                if (_abogadoSeleccionado != null) ...[
                  const Divider(height: 32),
                  Text(
                    '2. Elige Día y Hora con ${_abogadoSeleccionado!['nombre_completo']}',
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),
                  _construirCalendarioCliente(),
                ],

                // PASO 3: DATOS BANCARIOS Y FORMULARIO DE REPORTE DE PAGO
                if (_abogadoSeleccionado != null && _horarioSeleccionado != null) ...[
                  const Divider(height: 32),
                  Builder(
                    builder: (context) {
                      final double tarifaUsd = double.tryParse((_abogadoSeleccionado!['tarifa_personalizada'] ?? 0).toString()) ?? 0;
                      final double tasaBcv = double.tryParse(_configPagos['tasa_bcv_usd'] ?? '0') ?? 0;
                      final String fechaValorBcv = _configPagos['tasa_bcv_fecha_valor'] ?? '';
                      final String montoBsExacto = (tarifaUsd * tasaBcv).toStringAsFixed(2);
                      final bool esBolivares = _metodoPago == 'pago_movil' || _metodoPago == 'transferencia_nacional';

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '3. Reportar Pago (USD ${tarifaUsd.toStringAsFixed(2)}${tasaBcv > 0 ? ' · Bs. $montoBsExacto' : ''})',
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 10),
                          if (_metodosHabilitados.isEmpty)
                            const Card(
                              child: Padding(
                                padding: EdgeInsets.all(16),
                                child: Text('No hay métodos de pago activos en este momento. Contacta a soporte.'),
                              ),
                            )
                          else ...[
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: Colors.amber.shade50,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: Colors.amber.shade300),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (esBolivares && tasaBcv > 0) ...[
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            'Monto exacto a transferir: Bs. $montoBsExacto\n(USD ${tarifaUsd.toStringAsFixed(2)} × Tasa BCV: Bs. $tasaBcv${fechaValorBcv.isNotEmpty ? ' · Fecha valor: $fechaValorBcv' : ''})',
                                            style: TextStyle(
                                              fontWeight: FontWeight.bold,
                                              color: Colors.amber.shade900,
                                              fontSize: 13.5,
                                            ),
                                          ),
                                        ),
                                        IconButton(
                                          icon: const Icon(Icons.copy, size: 20),
                                          tooltip: 'Copiar monto en Bs.',
                                          onPressed: () {
                                            Clipboard.setData(ClipboardData(text: montoBsExacto));
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              SnackBar(content: Text('Monto copiado: Bs. $montoBsExacto')),
                                            );
                                          },
                                        ),
                                      ],
                                    ),
                                    const Divider(height: 16),
                                  ],
                                  const Text('Datos para realizar tu pago:', style: TextStyle(fontWeight: FontWeight.bold)),
                                  const SizedBox(height: 6),
                                  if (_metodosHabilitados.contains('pago_movil'))
                                    Text('• Pago Móvil: ${_configPagos['datos_pago_movil'] ?? ''}'),
                                  if (_metodosHabilitados.contains('transferencia_nacional'))
                                    Text('• Transferencia Nacional: ${_configPagos['datos_transferencia'] ?? ''}'),
                                  if (_metodosHabilitados.contains('zelle'))
                                    Text('• Zelle: ${_configPagos['datos_zelle'] ?? ''}'),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                          ],
                        ],
                      );
                    },
                  ),
                  if (_metodosHabilitados.isNotEmpty)
                    Form(
                      key: _formPagoKey,
                      child: Column(
                        children: [
                          SegmentedButton<String>(
                            segments: [
                              if (_metodosHabilitados.contains('pago_movil'))
                                const ButtonSegment(value: 'pago_movil', label: Text('Pago Móvil')),
                              if (_metodosHabilitados.contains('transferencia_nacional'))
                                const ButtonSegment(value: 'transferencia_nacional', label: Text('Transferencia')),
                              if (_metodosHabilitados.contains('zelle'))
                                const ButtonSegment(value: 'zelle', label: Text('Zelle')),
                            ],
                            selected: {_metodoPago},
                            onSelectionChanged: (v) => setState(() => _metodoPago = v.first),
                          ),
                          const SizedBox(height: 14),
                          TextFormField(
                            controller: _titularCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Nombre del Titular de la Cuenta *',
                              prefixIcon: Icon(Icons.person),
                            ),
                            validator: (v) => v == null || v.trim().length < 3 ? 'Ingresa el nombre del titular' : null,
                          ),
                          const SizedBox(height: 12),

                          // Cédula / RIF con selector de formato (V-, E-, J-, G-, P-)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width: 120,
                                child: SelectorTeclado<String>(
                                  label: 'Tipo',
                                  value: _tipoDocumento,
                                  items: const [
                                    DropdownMenuItem(value: 'V-', child: Text('V-')),
                                    DropdownMenuItem(value: 'E-', child: Text('E-')),
                                    DropdownMenuItem(value: 'J-', child: Text('J-')),
                                    DropdownMenuItem(value: 'G-', child: Text('G-')),
                                    DropdownMenuItem(value: 'P-', child: Text('P-')),
                                  ],
                                  onChanged: (v) => setState(() => _tipoDocumento = v ?? 'V-'),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: TextFormField(
                                  controller: _documentoCtrl,
                                  keyboardType: TextInputType.number,
                                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                                  decoration: const InputDecoration(
                                    labelText: 'Número de Documento *',
                                    hintText: 'Ej: 12345678',
                                  ),
                                  validator: (v) => v == null || v.trim().length < 5 ? 'Ingresa el número sin puntos' : null,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),

                          if (_metodoPago != 'zelle') ...[
                            TextFormField(
                              controller: _telefonoCtrl,
                              keyboardType: TextInputType.phone,
                              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+\-]'))],
                              decoration: const InputDecoration(
                                labelText: 'Teléfono Emisor *',
                                hintText: 'Ej: 0412-1234567 o +584121234567',
                                helperText: 'Formato válido: 0412-1234567 o +584121234567',
                                prefixIcon: Icon(Icons.phone_android),
                              ),
                              validator: FormValidators.validarTelefono,
                            ),
                            const SizedBox(height: 12),
                            SelectorTeclado<String>(
                              label: 'Banco de Origen (Código y Nombre) *',
                              icon: Icons.account_balance,
                              value: _bancoSeleccionado,
                              items: _bancosVenezuela.map((b) {
                                return DropdownMenuItem<String>(value: b, child: Text(b));
                              }).toList(),
                              onChanged: (v) => setState(() => _bancoSeleccionado = v ?? _bancosVenezuela.first),
                            ),
                            const SizedBox(height: 12),
                          ],

                          TextFormField(
                            controller: _referenciaCtrl,
                            maxLength: 30,
                            decoration: const InputDecoration(
                              labelText: 'Número de Referencia Completo *',
                              hintText: 'Ej: 0000123456789',
                              helperText: 'Por favor coloca todo el número de referencia completo del comprobante.',
                              prefixIcon: Icon(Icons.receipt_long),
                            ),
                            validator: (v) => v == null || v.trim().length < 4 ? 'Ingresa la referencia completa' : null,
                          ),
                          const SizedBox(height: 20),
                          SizedBox(
                            width: double.infinity,
                            height: 50,
                            child: FilledButton.icon(
                              onPressed: _enviandoPago ? null : _enviarReportePago,
                              icon: const Icon(Icons.check_circle),
                              label: Text(_enviandoPago ? 'Registrando pago...' : 'Confirmar Horario y Reportar Pago'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
            ),
          ),
        ),
      ),
    );
  }
}

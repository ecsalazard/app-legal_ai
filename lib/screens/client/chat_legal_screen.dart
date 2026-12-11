import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../main.dart';

class ChatLegalScreen extends StatefulWidget {
  final String casoId;
  const ChatLegalScreen({super.key, required this.casoId});

  @override
  State<ChatLegalScreen> createState() => _ChatLegalScreenState();
}

class _ChatLegalScreenState extends State<ChatLegalScreen> {
  bool _cargando = true;
  bool _enviando = false;
  Map<String, dynamic>? _caso;
  List<Map<String, dynamic>> _mensajes = [];

  final _mensajeCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();

  @override
  void initState() {
    super.initState();
    _cargarCasoYMensajes();
  }

  @override
  void dispose() {
    _mensajeCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _cargarCasoYMensajes() async {
    try {
      final resCaso = await supabase
          .from('casos_legales')
          .select('*, ramas_derecho(nombre)')
          .eq('id', widget.casoId)
          .single();

      final resMensajes = await supabase
          .from('mensajes_ia')
          .select()
          .eq('caso_id', widget.casoId)
          .order('creado_en', ascending: true);

      if (mounted) {
        setState(() {
          _caso = resCaso;
          _mensajes = List<Map<String, dynamic>>.from(resMensajes);
          _cargando = false;
        });
        _bajarScroll();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _cargando = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  void _bajarScroll() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _enviarPregunta() async {
    final texto = _mensajeCtrl.text.trim();
    if (texto.isEmpty || _enviando || _caso == null) return;

    final realizadas = _caso!['preguntas_realizadas'] as int;
    final maximo = _caso!['max_preguntas_gratis'] as int;
    if (realizadas >= maximo) return;

    setState(() {
      _enviando = true;
      _mensajeCtrl.clear();
      _mensajes.add({'emisor': 'usuario', 'contenido': texto});
    });
    _bajarScroll();

    try {
      // 1. Insertar mensaje del usuario (El trigger en BD suma +1 al contador y valida el límite)
      await supabase.from('mensajes_ia').insert({
        'caso_id': widget.casoId,
        'emisor': 'usuario',
        'contenido': texto,
      });

      // 2. Invocar Edge Function legal-ai-chat (Gemini + RAG + Clasificación de Rama)
      final response = await supabase.functions.invoke(
        'legal-ai-chat',
        body: {
          'caso_id': widget.casoId,
          'pregunta': texto,
        },
      );

      if (response.status != 200) {
        throw Exception(response.data?['error'] ?? 'Error al consultar la IA');
      }

      // 3. Recargar caso y mensajes actualizados desde Supabase
      await _cargarCasoYMensajes();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudo procesar la consulta: $e'), backgroundColor: Colors.red),
        );
        await _cargarCasoYMensajes();
      }
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando || _caso == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final realizadas = _caso!['preguntas_realizadas'] as int;
    final maximo = _caso!['max_preguntas_gratis'] as int;
    final restantes = (maximo - realizadas).clamp(0, maximo);
    final limiteAlcanzado = restantes == 0;
    final ramaNombre = _caso!['ramas_derecho']?['nombre'];

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_caso!['titulo'] ?? 'Consulta Legal IA', style: const TextStyle(fontSize: 16)),
            Text(
              ramaNombre != null ? 'Rama detectada: $ramaNombre' : 'Asistente Jurídico Venezuela',
              style: const TextStyle(fontSize: 12, color: Colors.white70),
            ),
          ],
        ),
        backgroundColor: const Color(0xFF1B365D),
        foregroundColor: Colors.white,
      ),
      body: Column(
        children: [
          // Barra superior de contador de preguntas gratuitas
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            color: limiteAlcanzado ? Colors.orange.shade100 : Colors.blue.shade50,
            child: Row(
              children: [
                Icon(
                  limiteAlcanzado ? Icons.lock_clock : Icons.auto_awesome,
                  size: 18,
                  color: limiteAlcanzado ? Colors.orange.shade900 : const Color(0xFF1B365D),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    limiteAlcanzado
                        ? 'Has agotado tus $maximo preguntas gratuitas en este proceso.'
                        : 'Te quedan $restantes de $maximo preguntas gratuitas en este proceso.',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                      color: limiteAlcanzado ? Colors.orange.shade900 : const Color(0xFF1B365D),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Área de mensajes del chat
          Expanded(
            child: _mensajes.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24.0),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.balance, size: 54, color: Color(0xFF1B365D)),
                          const SizedBox(height: 12),
                          const Text(
                            'Cuéntame tu situación legal con tus propias palabras',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'No necesitas usar términos técnicos. Te orientaré según las leyes venezolanas y clasificaré tu caso automáticamente.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.grey.shade700),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.builder(
                    controller: _scrollCtrl,
                    padding: const EdgeInsets.all(16),
                    itemCount: _mensajes.length + (_enviando ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (_enviando && index == _mensajes.length) {
                        return const Align(
                          alignment: Alignment.centerLeft,
                          child: Padding(
                            padding: EdgeInsets.symmetric(vertical: 8),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                                SizedBox(width: 10),
                                Text('Analizando legislación venezolana...'),
                              ],
                            ),
                          ),
                        );
                      }

                      final msg = _mensajes[index];
                      final esUsuario = msg['emisor'] == 'usuario';

                      return Align(
                        alignment: esUsuario ? Alignment.centerRight : Alignment.centerLeft,
                        child: Container(
                          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: esUsuario ? const Color(0xFF1B365D) : Colors.grey.shade100,
                            borderRadius: BorderRadius.circular(14),
                            border: esUsuario ? null : Border.all(color: Colors.grey.shade300),
                          ),
                          child: SelectableText(
                            msg['contenido'] ?? '',
                            style: TextStyle(
                              color: esUsuario ? Colors.white : Colors.black87,
                              height: 1.4,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),

          // Zona inferior: Si alcanzó el límite muestra botón de contratar asesoría; si no, caja de texto
          if (limiteAlcanzado)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 8)],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    ramaNombre != null
                        ? 'Tu caso ha sido clasificado en: $ramaNombre.'
                        : 'Continúa tu caso con un abogado especialista.',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: FilledButton.icon(
                      icon: const Icon(Icons.workspace_premium),
                      label: const Text('Ver Abogados, Horarios y Tarifas (1 Hora)'),
                      onPressed: () {
                        // En la Fase 4 abriremos aquí el flujo de selección de categoría/abogado, horario y pago
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Abriendo selector de categoría, horario y pago (Fase 4)...'),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            )
          else
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12.0),
                child: Row(
                  children: [
                    Expanded(
                      child: CallbackShortcuts(
                        bindings: {
                          const SingleActivator(LogicalKeyboardKey.enter): _enviarPregunta,
                        },
                        child: TextField(
                          controller: _mensajeCtrl,
                          maxLines: 3,
                          minLines: 1,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _enviarPregunta(),
                          decoration: const InputDecoration(
                            hintText: 'Escribe tu consulta legal aquí...',
                            contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      onPressed: _enviando ? null : _enviarPregunta,
                      icon: const Icon(Icons.send),
                      tooltip: 'Enviar pregunta',
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

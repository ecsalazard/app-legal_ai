import 'package:flutter/material.dart';
import '../shared/mi_perfil_screen.dart';

class ClientPerfilTab extends StatelessWidget {
  const ClientPerfilTab({super.key});

  @override
  Widget build(BuildContext context) {
    return const MiPerfilWidget(mostrarOpcionesCliente: true);
  }
}

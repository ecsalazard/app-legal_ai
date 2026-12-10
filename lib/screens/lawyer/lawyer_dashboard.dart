import 'package:flutter/material.dart';
import '../../main.dart';

class LawyerDashboard extends StatelessWidget {
  const LawyerDashboard({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Portal del Abogado'),
        backgroundColor: const Color(0xFF2C5E4F), // Verde institucional para diferenciar el rol
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Cerrar sesión',
            onPressed: () => supabase.auth.signOut(),
          ),
        ],
      ),
      body: const Center(
        child: Text(
          'Bienvenido Abogado\nAquí verás tus citas agendadas, historial de preguntas IA del cliente y expedientes',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 18),
        ),
      ),
    );
  }
}

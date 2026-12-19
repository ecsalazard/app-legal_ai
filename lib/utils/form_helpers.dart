import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class FormValidators {
  /// Valida formato estricto de correo electrónico (ej. usuario@dominio.com)
  static String? validarEmail(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'El correo electrónico es obligatorio';
    }
    final regex = RegExp(r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$');
    if (!regex.hasMatch(value.trim())) {
      return 'Formato de correo inválido (ej. nombre@dominio.com)';
    }
    return null;
  }

  /// Valida teléfono móvil (10 a 15 dígitos, permite + al inicio, ej: +584121234567 o 04121234567)
  static String? validarTelefono(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'El teléfono móvil es obligatorio';
    }
    final limpio = value.trim().replaceAll(RegExp(r'[\s\-()]'), '');
    final regex = RegExp(r'^\+?[0-9]{10,15}$');
    if (!regex.hasMatch(limpio)) {
      return 'Teléfono inválido (ej. +584121234567 o 04121234567)';
    }
    return null;
  }

  /// Valida password (6 a 64 dígitos, acepta letras, números y símbolos)
  static const String leyendaPassword =
      'Mínimo 8 dígitos: incluye al menos 1 mayúscula, 1 minúscula y 1 número. Admite símbolos (!@#\$%&*).';

  static String? validarPassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'Ingresa una contraseña';
    }
    if (value.length < 8 || value.length > 64) {
      return 'La contraseña debe tener entre 8 y 64 caracteres';
    }
    if (!RegExp(r'[A-Z]').hasMatch(value)) {
      return 'Debe incluir al menos una letra mayúscula';
    }
    if (!RegExp(r'[a-z]').hasMatch(value)) {
      return 'Debe incluir al menos una letra minúscula';
    }
    if (!RegExp(r'[0-9]').hasMatch(value)) {
      return 'Debe incluir al menos un número';
    }

    const clavesComunes = [
      '12345678',
      '123456789',
      'password1',
      'qwerty123',
      'admin123',
      'venezuela1',
    ];
    if (clavesComunes.contains(value.toLowerCase())) {
      return 'Esta contraseña es muy común; elige una más segura';
    }

    return null;
  }

  /// Lista oficial de Estados de Venezuela
  static const List<String> estadosVenezuela = [
    'Distrito Capital',
    'Amazonas',
    'Anzoátegui',
    'Apure',
    'Aragua',
    'Barinas',
    'Bolívar',
    'Carabobo',
    'Cojedes',
    'Delta Amacuro',
    'Falcón',
    'Guárico',
    'La Guaira',
    'Lara',
    'Mérida',
    'Miranda',
    'Monagas',
    'Nueva Esparta',
    'Portuguesa',
    'Sucre',
    'Táchira',
    'Trujillo',
    'Yaracuy',
    'Zulia',
  ];

}

/// Selector desplegable con soporte completo de teclado (Flechas ↑ ↓ + Enter)
class SelectorTeclado<T> extends StatelessWidget {
  final String label;
  final T? value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;
  final IconData? icon;

  const SelectorTeclado({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
    this.icon,
  });

  void _moverSeleccion(int delta) {
    if (items.isEmpty) return;
    final idxActual = items.indexWhere((item) => item.value == value);
    final nuevoIdx = (idxActual + delta).clamp(0, items.length - 1);
    if (nuevoIdx != idxActual) {
      onChanged(items[nuevoIdx].value);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent) {
          if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
            _moverSeleccion(1);
            return KeyEventResult.handled;
          } else if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
            _moverSeleccion(-1);
            return KeyEventResult.handled;
          }
        }
        return KeyEventResult.ignored;
      },
      child: DropdownButtonFormField<T>(
        value: value,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: icon != null ? Icon(icon) : null,
          helperText: 'Usa ↑ ↓ para cambiar opción',
        ),
        items: items,
        onChanged: onChanged,
      ),
    );
  }
}
/// Campo de contraseña con botón de ojo que muestra la clave SOLO mientras se mantiene presionado
class CampoPasswordOjito extends StatefulWidget {
  final TextEditingController controller;
  final String labelText;
  final String? helperText;
  final int? helperMaxLines;
  final int? maxLength;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onFieldSubmitted;
  final FormFieldValidator<String>? validator;
  final IconData prefixIcon;

  const CampoPasswordOjito({
    super.key,
    required this.controller,
    required this.labelText,
    this.helperText,
    this.helperMaxLines,
    this.maxLength,
    this.textInputAction,
    this.onFieldSubmitted,
    this.validator,
    this.prefixIcon = Icons.lock_outline,
  });

  @override
  State<CampoPasswordOjito> createState() => _CampoPasswordOjitoState();
}

class _CampoPasswordOjitoState extends State<CampoPasswordOjito> {
  bool _ocultar = true;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: widget.controller,
      obscureText: _ocultar,
      maxLength: widget.maxLength,
      textInputAction: widget.textInputAction,
      onFieldSubmitted: widget.onFieldSubmitted,
      validator: widget.validator,
      decoration: InputDecoration(
        labelText: widget.labelText,
        prefixIcon: Icon(widget.prefixIcon),
        helperText: widget.helperText,
        helperMaxLines: widget.helperMaxLines,
        suffixIcon: IconButton(
          tooltip: _ocultar ? 'Mostrar contraseña' : 'Ocultar contraseña',
          icon: Icon(_ocultar ? Icons.visibility_off : Icons.visibility),
          onPressed: () => setState(() => _ocultar = !_ocultar),
        ),
      ),
    );
  }
}


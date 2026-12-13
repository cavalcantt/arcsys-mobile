import 'dart:ui';

bool get vozNativaDisponivel => false;

bool escutarVozNativa({
  required void Function(String texto) aoTranscrever,
  void Function(String parcial)? aoParcial,
  required void Function(String erro) aoErro,
  required VoidCallback aoTerminar,
}) {
  aoErro('Reconhecimento de voz nativo indisponível nesta plataforma.');
  aoTerminar();
  return false;
}

void pararVozNativa() {}

void falarVozNativa(String texto, {VoidCallback? aoTerminar}) {
  aoTerminar?.call();
}

void pararFalaNativa() {}

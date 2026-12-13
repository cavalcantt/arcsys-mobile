import 'dart:ui';

bool get vozArcDisponivel => false;

bool escutarComandoArc({
  required void Function(String texto) aoTranscrever,
  void Function(String parcial)? aoParcial,
  required void Function(String erro) aoErro,
  required VoidCallback aoTerminar,
}) {
  aoErro('Reconhecimento de voz nativo indisponível nesta plataforma.');
  aoTerminar();
  return false;
}

void pararComandoArc() {}

bool escutarPalavraChaveArc({
  required void Function(String texto, bool finalizada) aoOuvir,
  required void Function(String erro) aoErro,
}) => false;

void pararPalavraChaveArc() {}

void falarVozArc(String texto, {String perfilVoz = 'auto', VoidCallback? aoTerminar}) {
  aoTerminar?.call();
}

bool tocarAudioBase64Arc(String mimeType, String dataBase64, {VoidCallback? aoTerminar}) {
  aoTerminar?.call();
  return false;
}

void pararFalaArc() {}

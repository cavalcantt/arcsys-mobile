// Fora do navegador (testes, e no futuro o Android com plugin próprio).
bool get gravacaoDisponivel => false;

Future<String?> comecarGravacao() async => 'Gravação de voz ainda não disponível neste aparelho. Digite a pergunta.';

Future<({String mime, String base64})?> pararGravacao() async => null;

void cancelarGravacao() {}

void tocarAudio(String mime, String base64, {void Function()? aoTerminar}) => aoTerminar?.call();

void pararAudio() {}

final _memoria = <String, String>{};

String? lerPreferencia(String chave) => _memoria[chave];

void salvarPreferencia(String chave, String valor) => _memoria[chave] = valor;

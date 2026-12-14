// Fora do navegador (testes). O aparelho de verdade terá o próprio firmware.
typedef AoTrecho = void Function(String mime, String base64);

bool get escutaDisponivel => false;

bool get escutando => false;

Future<String?> iniciarEscuta({required AoTrecho aoTrecho, void Function(double)? aoNivel, void Function(bool)? aoMudarFala}) async =>
    'Este aparelho ainda não consegue ouvir.';

void pararEscuta() {}

void pausarEscuta(bool pausar) {}

void tocarAudio(String mime, String base64, {void Function()? aoTerminar}) => aoTerminar?.call();

void pararAudio() {}

final _memoria = <String, String>{};

String? lerPreferencia(String chave) => _memoria[chave];

void salvarPreferencia(String chave, String valor) => _memoria[chave] = valor;

String? parametroDaPagina(String nome) => null;

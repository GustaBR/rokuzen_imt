import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../core/sessao.dart';
import 'package:pi_20262_imt/core/api/api_config.dart';
import 'package:pi_20262_imt/core/models/atendimento.dart';
import '../../core/theme/app_colors.dart';

class HistoricoPage extends StatefulWidget {
  const HistoricoPage({super.key});

  @override
  State<HistoricoPage> createState() => _HistoricoPageState();
}

class _HistoricoPageState extends State<HistoricoPage> {
  late Future<List<Atendimento>> futureAtendimentos;

  final TextEditingController _buscaController =
      TextEditingController();

  String _filtroNome = '';

  DateTime? _dataInicial;
  DateTime? _dataFinal;

  DateTime? _dataInicialAplicada;
  DateTime? _dataFinalAplicada;

  // Ordenação: true = mais recentes primeiro.
  bool _maisRecentesPrimeiro = true;

  static const Color _verde = Color(0xFF9AB946);
  static const Color _verdeClaro = Color(0xFFF0F4E5);
  static const Color _marrom = Color(0xFF694300);
  static const Color _texto = Color(0xFF292929);
  static const Color _cinza = Color(0xFF777777);
  static const Color _borda = Color(0xFFE7E2D6);
  static const Color _branco = Colors.white;

  @override
  void initState() {
    super.initState();
    futureAtendimentos = _carregarAtendimentos();
  }

  @override
  void dispose() {
    _buscaController.dispose();
    super.dispose();
  }

  Future<List<Atendimento>> _carregarAtendimentos() async {
    final usuario = Sessao.usuario;

    if (usuario == null) {
      throw Exception('Usuário não autenticado.');
    }

    return getAtendimentosById(usuario.id);
  }

  Future<void> _recarregarAtendimentos() async {
    setState(() {
      futureAtendimentos = _carregarAtendimentos();
    });
  }

  Future<List<Atendimento>> getAtendimentosById(String id) async {
    final baseUrl = ApiConfig.baseUrl;

    final resposta = await http.get(
      Uri.parse('$baseUrl/api/atendimentos/$id'),
      headers: {
        'Content-Type': 'application/json',
      },
    ).timeout(const Duration(seconds: 10));

    if (resposta.statusCode != 200) {
      throw Exception(
        'O servidor retornou o erro ${resposta.statusCode}.',
      );
    }

    final data = jsonDecode(resposta.body) as Map<String, dynamic>;
    final atendimentos = data['atendimentos'] as List<dynamic>;

    return atendimentos
        .map(
          (a) => Atendimento.fromJson(
            a as Map<String, dynamic>,
          ),
        )
        .toList();
  }

  // Pesquisa pelo nome em tempo real.
  void _atualizarBusca(String valor) {
    setState(() {
      _filtroNome = valor.trim().toLowerCase();
    });
  }

  void _limparFiltros() {
    setState(() {
      _buscaController.clear();
      _filtroNome = '';

      _dataInicial = null;
      _dataFinal = null;

      _dataInicialAplicada = null;
      _dataFinalAplicada = null;
    });
  }

  Future<void> _selecionarData(bool inicial) async {
    final selecionada = await showDatePicker(
      context: context,
      initialDate: inicial
          ? (_dataInicial ?? DateTime.now())
          : (_dataFinal ?? _dataInicial ?? DateTime.now()),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      locale: const Locale('pt', 'BR'),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: _verde,
              onPrimary: Colors.white,
              surface: Colors.white,
              onSurface: _texto,
            ),
          ),
          child: child!,
        );
      },
    );

    if (selecionada == null || !mounted) return;

    setState(() {
      if (inicial) {
        _dataInicial = selecionada;
      } else {
        _dataFinal = selecionada;
      }

      // Aplica automaticamente somente quando o intervalo é válido.
      if (_dataInicial != null &&
          _dataFinal != null &&
          _dataInicial!.isAfter(_dataFinal!)) {
        _dataInicial = inicial ? selecionada : _dataInicial;
        _dataFinal = inicial ? _dataFinal : selecionada;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'A data inicial não pode ser posterior à data final.',
            ),
          ),
        );
        return;
      }

      _dataInicialAplicada = _dataInicial;
      _dataFinalAplicada = _dataFinal;
    });
  }

  List<Atendimento> _filtrarAtendimentos(
    List<Atendimento> atendimentos,
  ) {
    final filtrados = atendimentos.where((atendimento) {
      // Filtro por nome: independente das datas.
      final correspondeNome = atendimento.cliente
          .toLowerCase()
          .contains(_filtroNome);

      if (!correspondeNome) return false;

      // Filtro pela data inicial.
      if (_dataInicialAplicada != null) {
        final inicio = DateTime(
          _dataInicialAplicada!.year,
          _dataInicialAplicada!.month,
          _dataInicialAplicada!.day,
        );

        if (atendimento.inicio.isBefore(inicio)) {
          return false;
        }
      }

      // Filtro pela data final: inclui o dia inteiro.
      if (_dataFinalAplicada != null) {
        final fimExclusivo = DateTime(
          _dataFinalAplicada!.year,
          _dataFinalAplicada!.month,
          _dataFinalAplicada!.day,
        ).add(const Duration(days: 1));

        if (!atendimento.inicio.isBefore(fimExclusivo)) {
          return false;
        }
      }

      return true;
    }).toList();

    // Ordenação conforme a opção selecionada.
    filtrados.sort(
      (a, b) => _maisRecentesPrimeiro
          ? b.inicio.compareTo(a.inicio)
          : a.inicio.compareTo(b.inicio),
    );

    return filtrados;
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.fundoConteudo,
      child: FutureBuilder<List<Atendimento>>(
        future: futureAtendimentos,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(
                color: _verde,
              ),
            );
          }

          if (snapshot.hasError) {
            return _mensagemErro();
          }

          if (!snapshot.hasData || snapshot.data!.isEmpty) {
            return _conteudoVazio();
          }

          final atendimentosFiltrados =
              _filtrarAtendimentos(snapshot.data!);

          return LayoutBuilder(
            builder: (context, constraints) {
              final largura = constraints.maxWidth;
              final compacto = largura < 700;

              return SingleChildScrollView(
                padding: EdgeInsets.all(compacto ? 14 : 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _cabecalho(),
                    const SizedBox(height: 24),
                    _painelFiltros(largura),
                    const SizedBox(height: 24),
                    _cabecalhoResultados(
                      atendimentosFiltrados.length,
                    ),
                    const SizedBox(height: 14),

                    if (atendimentosFiltrados.isEmpty)
                      _nenhumResultado()
                    else
                      ...atendimentosFiltrados.map(
                        (atendimento) => Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _cardAtendimento(
                            atendimento,
                            compacto,
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  // Cabeçalho principal.
  Widget _cabecalho() {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            color: _verdeClaro,
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(
            Icons.assignment_outlined,
            color: _marrom,
            size: 30,
          ),
        ),
        const SizedBox(width: 14),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Histórico de consultas',
                style: TextStyle(
                  fontSize: 23,
                  fontWeight: FontWeight.bold,
                  color: _marrom,
                ),
              ),
              SizedBox(height: 4),
              Text(
                'Visualize e filtre todos os atendimentos realizados.',
                style: TextStyle(
                  fontSize: 13,
                  color: _cinza,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // Painel de filtros.
  Widget _painelFiltros(double largura) {
    final compacto = largura < 700;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: _branco,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _borda),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.filter_alt_outlined,
                color: _marrom,
                size: 21,
              ),
              const SizedBox(width: 8),
              const Text(
                'Filtros',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  color: _marrom,
                ),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: _limparFiltros,
                icon: const Icon(Icons.refresh, size: 17),
                label: const Text('Limpar filtros'),
                style: TextButton.styleFrom(
                  foregroundColor: _verde,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          if (compacto) ...[
            _campoBusca(),
            const SizedBox(height: 14),
            _campoData(true),
            const SizedBox(height: 14),
            _campoData(false),
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(flex: 2, child: _campoBusca()),
                const SizedBox(width: 12),
                Expanded(child: _campoData(true)),
                const SizedBox(width: 12),
                Expanded(child: _campoData(false)),
              ],
            ),
        ],
      ),
    );
  }

  Widget _campoBusca() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Buscar paciente',
          style: TextStyle(
            color: _texto,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 7),
        TextField(
          controller: _buscaController,
          onChanged: _atualizarBusca,
          decoration: InputDecoration(
            hintText: 'Buscar por paciente...',
            hintStyle: const TextStyle(
              color: _cinza,
              fontSize: 13,
            ),
            prefixIcon: const Icon(
              Icons.search,
              color: _cinza,
              size: 20,
            ),
            suffixIcon: _filtroNome.isNotEmpty
                ? IconButton(
                    onPressed: () {
                      _buscaController.clear();
                      _atualizarBusca('');
                    },
                    icon: const Icon(Icons.close, size: 18),
                  )
                : null,
            filled: true,
            fillColor: const Color(0xFFFCFBF8),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 13,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(9),
              borderSide: const BorderSide(color: _borda),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(9),
              borderSide: const BorderSide(color: _borda),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(9),
              borderSide: const BorderSide(color: _verde, width: 1.5),
            ),
          ),
        ),
      ],
    );
  }

  Widget _campoData(bool inicial) {
    final data = inicial ? _dataInicial : _dataFinal;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          inicial ? 'Data inicial' : 'Data final',
          style: const TextStyle(
            color: _texto,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 7),
        InkWell(
          onTap: () => _selecionarData(inicial),
          borderRadius: BorderRadius.circular(9),
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 14,
            ),
            decoration: BoxDecoration(
              color: const Color(0xFFFCFBF8),
              border: Border.all(color: _borda),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.calendar_today_outlined,
                  size: 17,
                  color: _cinza,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    data == null
                        ? 'DD/MM/AAAA'
                        : _formatarData(data),
                    style: TextStyle(
                      fontSize: 13,
                      color: data == null ? _cinza : _texto,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // Cabeçalho dos resultados e seletor de ordenação.
  Widget _cabecalhoResultados(int quantidade) {
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 16,
      runSpacing: 12,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Atendimentos encontrados',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: _marrom,
              ),
            ),
            const SizedBox(width: 14),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 7,
              ),
              decoration: BoxDecoration(
                color: _verdeClaro,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                '$quantidade ${quantidade == 1 ? 'atendimento' : 'atendimentos'}',
                style: const TextStyle(
                  color: _marrom,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Ordenar por:',
              style: TextStyle(
                fontSize: 13,
                color: _texto,
              ),
            ),
            const SizedBox(width: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: _branco,
                border: Border.all(color: _borda),
                borderRadius: BorderRadius.circular(10),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<bool>(
                  value: _maisRecentesPrimeiro,
                  borderRadius: BorderRadius.circular(10),
                  style: const TextStyle(
                    fontSize: 13,
                    color: _texto,
                  ),
                  items: const [
                    DropdownMenuItem<bool>(
                      value: true,
                      child: Text('Data (mais recente)'),
                    ),
                    DropdownMenuItem<bool>(
                      value: false,
                      child: Text('Data (mais antiga)'),
                    ),
                  ],
                  onChanged: (valor) {
                    if (valor == null) return;

                    setState(() {
                      _maisRecentesPrimeiro = valor;
                    });
                  },
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  // Card de cada consulta.
  Widget _cardAtendimento(
    Atendimento atendimento,
    bool compacto,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _branco,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: _borda),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.025),
            blurRadius: 5,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: compacto
          ? _cardCompacto(atendimento)
          : _cardDesktop(atendimento),
    );
  }

  Widget _cardDesktop(Atendimento atendimento) {
    return Row(
      children: [
        _iconeData(),
        const SizedBox(width: 14),
        SizedBox(
          width: 175,
          child: _informacaoData(atendimento.inicio),
        ),
        Container(
          height: 65,
          width: 1,
          color: _borda,
          margin: const EdgeInsets.symmetric(horizontal: 18),
        ),
        Expanded(
          child: _informacoesAtendimento(atendimento),
        ),
        const SizedBox(width: 18),
        TextButton(
          onPressed: () => _mostrarDetalhes(atendimento),
          style: TextButton.styleFrom(
            foregroundColor: _marrom,
            textStyle: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Ver detalhes'),
              SizedBox(width: 8),
              Icon(Icons.chevron_right, size: 22),
            ],
          ),
        ),
      ],
    );
  }

  Widget _cardCompacto(Atendimento atendimento) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            _iconeData(),
            const SizedBox(width: 12),
            Expanded(
              child: _informacaoData(atendimento.inicio),
            ),
          ],
        ),
        const SizedBox(height: 14),
        const Divider(color: _borda, height: 1),
        const SizedBox(height: 14),
        _informacoesAtendimento(atendimento),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: () => _mostrarDetalhes(atendimento),
            icon: const Icon(Icons.chevron_right, size: 20),
            label: const Text('Ver detalhes'),
            style: TextButton.styleFrom(foregroundColor: _marrom),
          ),
        ),
      ],
    );
  }

  Widget _iconeData() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _verdeClaro,
        borderRadius: BorderRadius.circular(11),
      ),
      child: const Icon(
        Icons.calendar_month_outlined,
        color: _marrom,
        size: 25,
      ),
    );
  }

  Widget _informacaoData(DateTime data) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _diaDaSemana(data),
          style: const TextStyle(
            fontSize: 12,
            color: _cinza,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          _dataPorExtenso(data),
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: _marrom,
          ),
        ),
      ],
    );
  }

  Widget _informacoesAtendimento(Atendimento atendimento) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.person_outline, size: 18, color: _cinza),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                atendimento.cliente,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: _texto,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 9),
        Row(
          children: [
            const Icon(Icons.access_time, size: 17, color: _cinza),
            const SizedBox(width: 8),
            Text(
              '${_formatarHorario(atendimento.inicio)} – ${_formatarHorario(atendimento.fim)}',
              style: const TextStyle(fontSize: 13, color: _cinza),
            ),
          ],
        ),
        const SizedBox(height: 9),
        Row(
          children: [
            const Icon(Icons.payments_outlined, size: 17, color: _cinza),
            const SizedBox(width: 8),
            Text(
              'Valor: ${atendimento.valor != null ? 'R\$ ${atendimento.valor!.toStringAsFixed(2)}' : 'Não informado'}',
              style: const TextStyle(fontSize: 13, color: _cinza),
            ),
          ],
        ),
      ],
    );
  }

  void _mostrarDetalhes(Atendimento atendimento) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: _branco,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        title: const Text(
          'Detalhes do atendimento',
          style: TextStyle(color: _marrom, fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _linhaDetalhe(Icons.person_outline, 'Paciente', atendimento.cliente),
            const SizedBox(height: 12),
            _linhaDetalhe(
              Icons.calendar_today_outlined,
              'Data',
              _dataPorExtenso(atendimento.inicio),
            ),
            const SizedBox(height: 12),
            _linhaDetalhe(
              Icons.access_time,
              'Horário',
              '${_formatarHorario(atendimento.inicio)} – ${_formatarHorario(atendimento.fim)}',
            ),
            const SizedBox(height: 12),
            _linhaDetalhe(
              Icons.payments_outlined,
              'Valor',
              atendimento.valor != null
                  ? 'R\$ ${atendimento.valor!.toStringAsFixed(2)}'
                  : 'Não informado',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Fechar', style: TextStyle(color: _verde)),
          ),
        ],
      ),
    );
  }

  Widget _linhaDetalhe(IconData icone, String titulo, String valor) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icone, size: 19, color: _marrom),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(titulo, style: const TextStyle(fontSize: 12, color: _cinza)),
              const SizedBox(height: 2),
              Text(
                valor,
                style: const TextStyle(
                  fontSize: 14,
                  color: _texto,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _nenhumResultado() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 45, horizontal: 20),
      decoration: BoxDecoration(
        color: _branco,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: _borda),
      ),
      child: const Column(
        children: [
          Icon(
            Icons.search_off,
            size: 42,
            color: _cinza,
          ),
          SizedBox(height: 12),
          Text(
            'Nenhum atendimento encontrado',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: _marrom,
            ),
          ),
          SizedBox(height: 5),
          Text(
            'Tente alterar os filtros da pesquisa.',
            style: TextStyle(
              fontSize: 13,
              color: _cinza,
            ),
          ),
        ],
      ),
    );
  }

  Widget _conteudoVazio() {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.event_busy, size: 45, color: _cinza),
          SizedBox(height: 12),
          Text(
            'Nenhum atendimento encontrado.',
            style: TextStyle(color: _cinza),
          ),
        ],
      ),
    );
  }

  Widget _mensagemErro() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline,
              size: 45,
              color: Colors.redAccent,
            ),
            const SizedBox(height: 12),
            const Text(
              'Não foi possível carregar os atendimentos.',
              textAlign: TextAlign.center,
              style: TextStyle(color: _texto),
            ),
            const SizedBox(height: 14),
            ElevatedButton.icon(
              onPressed: _recarregarAtendimentos,
              icon: const Icon(Icons.refresh),
              label: const Text('Tentar novamente'),
              style: ElevatedButton.styleFrom(
                backgroundColor: _verde,
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatarHorario(DateTime data) {
    final hora = data.hour.toString().padLeft(2, '0');
    final minuto = data.minute.toString().padLeft(2, '0');

    return '$hora:$minuto';
  }

  String _formatarData(DateTime data) {
    final dia = data.day.toString().padLeft(2, '0');
    final mes = data.month.toString().padLeft(2, '0');

    return '$dia/$mes/${data.year}';
  }

  String _diaDaSemana(DateTime data) {
    const dias = [
      'Segunda-feira',
      'Terça-feira',
      'Quarta-feira',
      'Quinta-feira',
      'Sexta-feira',
      'Sábado',
      'Domingo',
    ];

    return dias[data.weekday - 1];
  }

  String _dataPorExtenso(DateTime data) {
    const meses = [
      'janeiro',
      'fevereiro',
      'março',
      'abril',
      'maio',
      'junho',
      'julho',
      'agosto',
      'setembro',
      'outubro',
      'novembro',
      'dezembro',
    ];

    return '${data.day} de ${meses[data.month - 1]} de ${data.year}';
  }
}
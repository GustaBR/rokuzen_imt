
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import '../agenda/agenda_service.dart';
import '../agenda/datas.dart';

class InicioPage extends StatefulWidget {
  const InicioPage({super.key});

  @override
  State<InicioPage> createState() => _InicioPageState();
}

class _InicioPageState extends State<InicioPage>
    with WidgetsBindingObserver {
  final AgendaService _agendaService = AgendaService();

  Timer? _timerAtualizacaoDia;

  late DateTime _hoje;
  AgendaDados? _dados;
  bool _carregando = false;
  String? _erro;

  // Dados dos pacientes recentes.
  List<Atendimento> _pacientesRecentes = [];
  bool _carregandoPacientes = false;
  String? _erroPacientes;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addObserver(this);

    _hoje = soData(DateTime.now());
    _carregarAgenda();
    _carregarPacientesRecentes();

    // Verifica a mudança de dia a cada minuto.
    _timerAtualizacaoDia = Timer.periodic(
      const Duration(minutes: 1),
      (_) => _verificarMudancaDeDia(),
    );
  }

  // Verifica se a data atual mudou.
  void _verificarMudancaDeDia() {
    final hojeAtual = soData(DateTime.now());

    final mudouDeDia = hojeAtual.year != _hoje.year ||
        hojeAtual.month != _hoje.month ||
        hojeAtual.day != _hoje.day;

    if (mudouDeDia) {
      setState(() {
        _hoje = hojeAtual;
        _dados = null;
      });

      // Atualiza a agenda e os pacientes recentes.
      _carregarAgenda();
      _carregarPacientesRecentes();
    }
  }

  // Verifica a data quando o aplicativo volta ao primeiro plano.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _verificarMudancaDeDia();
    }
  }

  // Busca os dados da agenda no backend.
  Future<void> _carregarAgenda() async {
    setState(() {
      _carregando = true;
      _erro = null;
    });

    try {
      final inicioSemana = inicioDaSemana(_hoje);

      final dados = await _agendaService.buscar(
        inicioSemana,
        inicioSemana.add(const Duration(days: 7)),
      );

      if (!mounted) return;

      setState(() {
        _dados = dados;
      });
    } on AgendaException catch (e) {
      if (!mounted) return;

      setState(() {
        _erro = e.mensagem;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _erro = 'Não foi possível carregar a agenda.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _carregando = false;
        });
      }
    }
  }

  // Busca os três pacientes com atendimentos mais recentes.
  Future<void> _carregarPacientesRecentes() async {
    setState(() {
      _carregandoPacientes = true;
      _erroPacientes = null;
    });

    try {
      // Busca os atendimentos dos últimos 90 dias.
      final fim = DateTime(
        _hoje.year,
        _hoje.month,
        _hoje.day,
      ).add(const Duration(days: 1));

      final inicio = fim.subtract(const Duration(days: 90));

      final dados = await _agendaService.buscar(inicio, fim);

      if (!mounted) return;

      // Mantém somente o atendimento mais recente de cada paciente.
      final Map<String, Atendimento> pacientes = {};

      for (final atendimento in dados.atendimentos) {
        final id = atendimento.clienteId?.trim();

        // Prioriza o ID. Caso não exista, utiliza o nome.
        final chave = (id != null && id.isNotEmpty)
            ? id
            : atendimento.cliente.trim().toLowerCase();

        final existente = pacientes[chave];

        if (existente == null ||
            atendimento.inicio.isAfter(existente.inicio)) {
          pacientes[chave] = atendimento;
        }
      }

      // Ordena do atendimento mais recente para o mais antigo.
      final recentes = pacientes.values.toList()
        ..sort((a, b) => b.inicio.compareTo(a.inicio));

      setState(() {
        _pacientesRecentes = recentes.take(3).toList();
      });
    } on AgendaException catch (e) {
      if (!mounted) return;

      setState(() {
        _erroPacientes = e.mensagem;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _erroPacientes =
            'Não foi possível carregar os pacientes recentes.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _carregandoPacientes = false;
        });
      }
    }
  }

  // Retorna somente os atendimentos do dia atual.
  List<Atendimento> get _atendimentosDeHoje {
    if (_dados == null) return [];

    return _dados!.atendimentos
        .where((atendimento) => mesmoDia(atendimento.inicio, _hoje))
        .toList()
      ..sort((a, b) => a.inicio.compareTo(b.inicio));
  }

  // Formata a data atual.
  String get _dataFormatada {
    const dias = [
      'segunda-feira',
      'terça-feira',
      'quarta-feira',
      'quinta-feira',
      'sexta-feira',
      'sábado',
      'domingo',
    ];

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

    return '${dias[_hoje.weekday - 1]}, '
        '${_hoje.day} de ${meses[_hoje.month - 1]}';
  }

  // Formata a data do último atendimento.
  String _formatarData(DateTime data) {
    final dia = data.day.toString().padLeft(2, '0');
    final mes = data.month.toString().padLeft(2, '0');

    return '$dia/$mes/${data.year}';
  }

  // Gera as iniciais do nome do paciente.
  String _iniciais(String nome) {
    final partes = nome
        .trim()
        .split(RegExp(r'\s+'))
        .where((parte) => parte.isNotEmpty)
        .toList();

    if (partes.isEmpty) return '?';

    if (partes.length == 1) {
      return partes.first.substring(
        0,
        1,
      ).toUpperCase();
    }

    return '${partes.first[0]}${partes.last[0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final mobile = constraints.maxWidth < 700;

        return SingleChildScrollView(
          padding: EdgeInsets.all(mobile ? 16 : 28),
          child: mobile
              ? Column(
                  children: [
                    _cartaoAgendaHoje(context, true),
                    const SizedBox(height: 16),
                    _cartaoPacientesRecentes(context, true),
                  ],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _cartaoAgendaHoje(context, false),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: _cartaoPacientesRecentes(context, false),
                    ),
                  ],
                ),
        );
      },
    );
  }

  // Cartão da agenda de hoje.
  Widget _cartaoAgendaHoje(BuildContext context, bool mobile) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(mobile ? 16 : 24),
      decoration: BoxDecoration(
        color: AppColors.branco,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.borda),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 12,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.calendar_month_outlined,
                    color: AppColors.marrom,
                    size: 28,
                  ),
                  const SizedBox(width: 12),
                  Text(
                    'Agenda de hoje',
                    style: TextStyle(
                      color: AppColors.marrom,
                      fontSize: mobile ? 20 : 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              TextButton.icon(
                onPressed: () => context.go('/agenda'),
                icon: const Icon(Icons.arrow_forward, size: 18),
                label: const Text('Ver agenda completa'),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.marrom,
                  backgroundColor: AppColors.verdeFundo,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            _dataFormatada,
            style: const TextStyle(
              color: AppColors.cinza,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 14),
          const Divider(color: AppColors.borda),
          const SizedBox(height: 8),
          if (_carregando)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                child: CircularProgressIndicator(),
              ),
            )
          else if (_erro != null)
            _estadoVazio(
              _erro!,
              icone: Icons.error_outline,
            )
          else if (_atendimentosDeHoje.isEmpty)
            _estadoVazio(
              'Nenhum atendimento agendado para hoje.',
              icone: Icons.event_available_outlined,
            )
          else
            ...List.generate(
              _atendimentosDeHoje.length,
              (index) => _itemAtendimento(
                _atendimentosDeHoje[index],
                index == _atendimentosDeHoje.length - 1,
              ),
            ),
        ],
      ),
    );
  }

  // Item individual de atendimento.
  Widget _itemAtendimento(Atendimento atendimento, bool ultimo) {
    final duracao =
        atendimento.fim?.difference(atendimento.inicio).inMinutes;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 52,
            child: Text(
              hora(atendimento.inicio),
              style: const TextStyle(
                color: AppColors.marrom,
                fontWeight: FontWeight.bold,
                fontSize: 14,
              ),
            ),
          ),
          Container(
            width: 4,
            height: 42,
            decoration: BoxDecoration(
              color: AppColors.verde,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  atendimento.cliente,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.marrom,
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  atendimento.servico,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.cinza,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          if (duracao != null) ...[
            const SizedBox(width: 8),
            Text(
              '$duracao min',
              style: const TextStyle(
                color: AppColors.cinza,
                fontSize: 11,
              ),
            ),
          ],
        ],
      ),
    );
  }

  // Estados de carregamento, erro e agenda vazia.
  Widget _estadoVazio(
    String mensagem, {
    required IconData icone,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        children: [
          Icon(
            icone,
            color: AppColors.cinza,
            size: 32,
          ),
          const SizedBox(height: 10),
          Text(
            mensagem,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.cinza,
              fontSize: 13,
            ),
          ),
          if (_erro != null) ...[
            const SizedBox(height: 12),
            TextButton.icon(
              onPressed: _carregarAgenda,
              icon: const Icon(Icons.refresh),
              label: const Text('Tentar novamente'),
            ),
          ],
        ],
      ),
    );
  }

  // Cartão de pacientes recentes.
  Widget _cartaoPacientesRecentes(
    BuildContext context,
    bool mobile,
  ) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(mobile ? 16 : 24),
      decoration: BoxDecoration(
        color: AppColors.branco,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.borda),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 12,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.people_outline,
                    color: AppColors.marrom,
                    size: 28,
                  ),
                  const SizedBox(width: 12),
                  Text(
                    'Pacientes recentes',
                    style: TextStyle(
                      color: AppColors.marrom,
                      fontSize: mobile ? 20 : 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              TextButton.icon(
                onPressed: () => context.go('/historico'),
                icon: const Icon(Icons.arrow_forward, size: 18),
                label: const Text('Ver todos'),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.marrom,
                  backgroundColor: AppColors.verdeFundo,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          const Divider(color: AppColors.borda),
          const SizedBox(height: 8),

          if (_carregandoPacientes)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                child: CircularProgressIndicator(),
              ),
            )
          else if (_erroPacientes != null)
            _estadoPacientesVazio(
              _erroPacientes!,
              Icons.error_outline,
              mostrarBotao: true,
            )
          else if (_pacientesRecentes.isEmpty)
            _estadoPacientesVazio(
              'Nenhum paciente encontrado nos últimos 90 dias.',
              Icons.people_outline,
            )
          else
            ...List.generate(
              _pacientesRecentes.length,
              (index) => _itemPaciente(
                _pacientesRecentes[index],
                index == _pacientesRecentes.length - 1,
              ),
            ),
        ],
      ),
    );
  }

  // Item individual de paciente.
  Widget _itemPaciente(Atendimento atendimento, bool ultimo) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          CircleAvatar(
            radius: 23,
            backgroundColor: AppColors.verdeFundo,
            child: Text(
              _iniciais(atendimento.cliente),
              style: const TextStyle(
                color: AppColors.marrom,
                fontWeight: FontWeight.bold,
                fontSize: 14,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  atendimento.cliente,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.marrom,
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Último atendimento: ${_formatarData(atendimento.inicio)}',
                  style: const TextStyle(
                    color: AppColors.cinza,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Estados de carregamento, erro e lista vazia dos pacientes.
  Widget _estadoPacientesVazio(
    String mensagem,
    IconData icone, {
    bool mostrarBotao = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        children: [
          Icon(
            icone,
            color: AppColors.cinza,
            size: 32,
          ),
          const SizedBox(height: 10),
          Text(
            mensagem,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.cinza,
              fontSize: 13,
            ),
          ),
          if (mostrarBotao) ...[
            const SizedBox(height: 12),
            TextButton.icon(
              onPressed: _carregarPacientesRecentes,
              icon: const Icon(Icons.refresh),
              label: const Text('Tentar novamente'),
            ),
          ],
        ],
      ),
    );
  }

  @override
  void dispose() {
    _timerAtualizacaoDia?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}

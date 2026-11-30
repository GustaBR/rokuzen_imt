import 'dart:convert';
import 'dart:io';

import 'package:bcrypt/bcrypt.dart';
import 'package:dart_frog/dart_frog.dart';
import 'package:mysql_dart/mysql_dart.dart';

/// POST /api/cliente/alterar_senha?cliente=ID
///
/// Recebe:
/// {
///   "senhaAtual": "...",
///   "novaSenha": "..."
/// }
Future<Response> onRequest(RequestContext context) async {
  if (context.request.method != HttpMethod.post) {
    return Response(statusCode: HttpStatus.methodNotAllowed);
  }

  final cliente = context.request.uri.queryParameters['cliente'] ?? '';

  if (cliente.isEmpty) {
    return _erro(HttpStatus.badRequest, 'Informe o cliente');
  }

  final Map<String, dynamic> dados;

  try {
    final corpo = jsonDecode(await context.request.body());

    if (corpo is! Map<String, dynamic>) {
      return _erro(HttpStatus.badRequest, 'Dados inválidos');
    }

    dados = corpo;
  } catch (_) {
    return _erro(HttpStatus.badRequest, 'Corpo da requisição inválido');
  }

  final senhaAtual = dados['senhaAtual'];
  final novaSenha = dados['novaSenha'];

  if (senhaAtual is! String ||
      novaSenha is! String ||
      senhaAtual.isEmpty ||
      novaSenha.isEmpty) {
    return _erro(
      HttpStatus.badRequest,
      'Informe a senha atual e a nova senha',
    );
  }

  if (novaSenha.length < 8) {
    return _erro(
      HttpStatus.badRequest,
      'A nova senha deve ter pelo menos 8 caracteres',
    );
  }

  if (senhaAtual == novaSenha) {
    return _erro(
      HttpStatus.badRequest,
      'A nova senha deve ser diferente da senha atual',
    );
  }

  final pool = context.read<MySQLConnectionPool>();

  try {
    final resultado = await pool.execute(
      '''
      SELECT senha_hash
      FROM maua_cli_acesso
      WHERE cli_ukey = :cliente
      LIMIT 1
      ''',
      {'cliente': cliente},
    );

    if (resultado.rows.isEmpty) {
      return _erro(HttpStatus.notFound, 'Conta do cliente não encontrada');
    }

    final hashAtual =
        resultado.rows.first.typedColByName<String>('senha_hash');

    if (hashAtual == null || !BCrypt.checkpw(senhaAtual, hashAtual)) {
      return _erro(HttpStatus.unauthorized, 'A senha atual está incorreta');
    }

    final novoHash = BCrypt.hashpw(
      novaSenha,
      BCrypt.gensalt(),
    );

    await pool.execute(
      '''
      UPDATE maua_cli_acesso
      SET senha_hash = :senhaHash
      WHERE cli_ukey = :cliente
      ''',
      {
        'senhaHash': novoHash,
        'cliente': cliente,
      },
    );

    return Response.json(
      body: {
        'mensagem': 'Senha alterada com sucesso',
      },
    );
  } catch (e, stackTrace) {
    stderr
      ..writeln('Erro ao alterar senha do cliente: $e')
      ..writeln(stackTrace);

    return _erro(
      HttpStatus.internalServerError,
      'Erro interno no servidor',
    );
  }
}

Response _erro(int status, String mensagem) {
  return Response.json(
    statusCode: status,
    body: {'erro': mensagem},
  );
}
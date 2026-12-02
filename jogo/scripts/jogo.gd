extends Control

enum Expressao { FELIZ = 1, SURPRESO = 2, BRAVO = 3 }

const CENA_DOCUMENTO := preload("res://scenes/documento.tscn")
const SCRIPT_BONEQUINHO := preload("res://scripts/bonequinho_fila.gd")
const CANDIDATOS_POR_TURNO := 5
const DICAS_DOCUMENTOS := {
	"rg": "Abra a identidade com dois cliques. Compare a foto com o rosto no guichê e confira a validade.",
	"ficha": "Abra a ficha e compare o nome com o da identidade.",
	"vestibular": "Abra a convocação. Compare o curso e o turno com a ficha e confira a nota de corte.",
	"historico": "Abra o histórico. Confira a conclusão do ensino médio e o carimbo oficial.",
}
const MOTIVOS_FRAUDE := {
	"rg_nome_divergente": "Nome no RG diverge da ficha.",
	"rg_foto_divergente": "Foto do RG não é do candidato.",
	"rg_vencido": "Identidade vencida.",
	"rg_tachado": "Validade da identidade adulterada.",
	"vestibular_reprovado": "Candidato não convocado no vestibular.",
	"vestibular_tachado": "Status do vestibular adulterado.",
	"vestibular_nota_tachada": "Nota do vestibular adulterada.",
	"vestibular_nota_baixa": "Nota abaixo do corte no vestibular.",
	"vestibular_curso_divergente": "Curso no vestibular diverge da ficha.",
	"vestibular_turno_divergente": "Turno no vestibular diverge da ficha.",
	"historico_tachado": "Nota adulterada no histórico.",
	"historico_ano_tachado": "Ano de conclusão adulterado no histórico.",
	"historico_sem_carimbo": "Histórico sem carimbo oficial.",
	"sem_carimbo": "Histórico sem carimbo oficial.",
	"ensino_medio_incompleto": "Ensino Médio não concluído.",
}

@onready var fila_externa: Control = $FilaExterna
@onready var janela_guiche: Control = $Janela
@onready var pessoa_sprite: TextureRect = $Janela/Pessoa
@onready var fala_candidato: Label = $Janela/FalaCandidato
@onready var area_documentos: Control = $AreaDocumentos
@onready var btn_proximo: Button = $BtnProximo
@onready var btn_bloco_notas: Button = $BtnBlocoNotas
@onready var area_carimbos: Control = $AreaCarimbos
@onready var painel_decisao: PanelContainer = $AreaCarimbos/PainelDecisao
@onready var btn_carimbos: Button = $BtnCarimbos
@onready var carimbo_aprovar = $AreaCarimbos/PainelDecisao/Conteudo/Ferramentas/Aprovar
@onready var carimbo_reprovar = $AreaCarimbos/PainelDecisao/Conteudo/Ferramentas/Reprovar
@onready var instrucao_carimbos: Label = $AreaCarimbos/PainelDecisao/Conteudo/Instrucao
@onready var grade_balcao: Control = $GradeBalcao
@onready var aviso_erro: PanelContainer = $GradeBalcao/AvisoErro
@onready var motivo_erro: Label = $GradeBalcao/AvisoErro/Conteudo/Texto/Motivo
@onready var btn_manual: Button = $PainelTurno/Cabecalho/Manual
@onready var progresso_turno: Label = $PainelTurno/Cabecalho/Progresso
@onready var dica_turno: Label = $PainelTurno/Dica
@onready var sobreposicao = $SobreposicaoTurno
@onready var sons = $SonsDoTurno
var saindo_do_resumo := false

## Quantidade de bonequinhos visíveis na fila lá fora
@export var tamanho_fila: int = 10
## Posição proporcional (0.0 a 1.0 da tela) onde os documentos do candidato pousam no balcão
@export var pos_bandeja_relativa: Vector2 = Vector2(0.08, 0.72)
## Posição proporcional (0.0 a 1.0 da tela) da fresta por onde os documentos saem
@export var pos_fresta_relativa: Vector2 = Vector2(0.11, 0.65)
## Posição proporcional (0.0 a 1.0 da tela) onde a Ficha de Requerimento aparece na mesa
@export var pos_ficha_relativa: Vector2 = Vector2(0.66, 0.36)

var em_transicao: bool = true
var tem_candidato_no_guiche: bool = false
var decisao_registrada: bool = false
var ficha_atual: TextureRect
var bonecos_fila: Array[Control] = []
var atendidos: int = 0
var avaliados: int = 0
var acertos: int = 0
var documentos_consultados: Dictionary = {}
var animacao_aviso: Tween
var animacao_carimbos: Tween
var carimbo_selecionado: Control

## Lista dinâmica com todos os personagens (01 a 48) descobertos na pasta assets/personagens
var todos_personagens: Array[String] = []
var baralho_personagens: Array[String] = []
var candidato_atual_id: String = ""
var dados_candidato_atual: Dictionary = {}

## Sistema de Pré-carregamento em Background (Fila de Buffer)
var fila_prontos: Array[Dictionary] = []
var gerando_em_background: bool = false
var aguardando_buffer_para_entrar: bool = false
var candidatos_preparados: int = 0


func _ready() -> void:
	randomize()
	painel_decisao.position.x = area_carimbos.size.x
	btn_carimbos.toggled.connect(_alternar_carimbos)
	carimbo_aprovar.selecao_solicitada.connect(_selecionar_carimbo)
	carimbo_reprovar.selecao_solicitada.connect(_selecionar_carimbo)
	btn_manual.pressed.connect(sobreposicao.mostrar_manual)
	btn_bloco_notas.pressed.connect(sobreposicao.mostrar_manual)
	sobreposicao.leitura_aberta.connect(sons.tocar.bind(&"documento_abrir"))
	sobreposicao.leitura_fechada.connect(sons.tocar.bind(&"documento_fechar"))
	sobreposicao.opcao_resumo_destacada.connect(_tocar_chiado_resumo)
	sobreposicao.reinicio_solicitado.connect(_sair_do_resumo.bind(get_tree().reload_current_scene))
	sobreposicao.menu_solicitado.connect(
		_sair_do_resumo.bind(get_tree().change_scene_to_file.bind("res://scenes/inicio.tscn"))
	)
	progresso_turno.text = "Atendidos 0/%d" % CANDIDATOS_POR_TURNO
	dica_turno.text = "Clique em Próximo para chamar o primeiro candidato."
	pessoa_sprite.visible = false
	pessoa_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_descobrir_personagens()
	
	# Assim que o jogo inicia, já dispara o pré-carregamento da 1ª pessoa em background sem travar nada!
	_disparar_precarregamento_background()
	
	await get_tree().process_frame
	_inicializar_fila_externa()
	em_transicao = false
	btn_proximo.disabled = false


func _tocar_chiado_resumo() -> void:
	if not saindo_do_resumo:
		sons.tocar(&"microfone")


func _sair_do_resumo(acao: Callable) -> void:
	if saindo_do_resumo:
		return
	saindo_do_resumo = true
	var carimbo: Tween = sons.tocar(&"carimbo")
	carimbo.finished.connect(func(): acao.call_deferred(), CONNECT_ONE_SHOT)


func _descobrir_personagens() -> void:
	todos_personagens.clear()
	var dir := DirAccess.open("res://assets/personagens")
	if dir:
		dir.list_dir_begin()
		var nome_pasta := dir.get_next()
		while nome_pasta != "":
			if dir.current_is_dir() and not nome_pasta.begins_with("."):
				if FileAccess.file_exists("res://assets/personagens/" + nome_pasta + "/sprite_01.png"):
					todos_personagens.append(nome_pasta)
			nome_pasta = dir.get_next()
		dir.list_dir_end()
	todos_personagens.sort()
	_reembaralhar_personagens()


func _reembaralhar_personagens() -> void:
	baralho_personagens = todos_personagens.duplicate()
	baralho_personagens.shuffle()


func _sortear_proximo_personagem() -> String:
	if baralho_personagens.is_empty():
		_reembaralhar_personagens()
	if baralho_personagens.is_empty():
		return "01"
	return baralho_personagens.pop_back()


## Dispara a geração procedural de um candidato em uma thread separada do WorkerThreadPool
func _disparar_precarregamento_background() -> void:
	if gerando_em_background or fila_prontos.size() >= 2 or candidatos_preparados >= CANDIDATOS_POR_TURNO:
		return
	
	gerando_em_background = true
	var slot := "slot_%d" % candidatos_preparados
	candidatos_preparados += 1
	var id_sorteado := _sortear_proximo_personagem()
	
	var dir_projeto := ProjectSettings.globalize_path("res://")
	var dir_documentos := dir_projeto.path_join("../documentos").simplify_path()
	var script_gerar := dir_documentos.path_join("gerar.py")
	var pasta_saida := ProjectSettings.globalize_path("user://documentos/" + slot)
	var pasta_exemplo := dir_projeto.path_join("assets/documentos_exemplo/" + slot)
	
	WorkerThreadPool.add_task(_tarefa_gerar_candidato_thread.bind(id_sorteado, script_gerar, pasta_saida, pasta_exemplo))


func _tarefa_gerar_candidato_thread(id_char: String, script_gerar: String, pasta_saida: String, pasta_exemplo: String) -> void:
	var pasta_documentos := pasta_exemplo
	if FileAccess.file_exists(script_gerar):
		var saida := []
		var python := "python" if OS.get_name() == "Windows" else "python3"
		var codigo := OS.execute(python, ["-X", "utf8", script_gerar, id_char, "--output", pasta_saida], saida, true)
		if codigo == 0:
			pasta_documentos = pasta_saida
	
	# Lê as 4 imagens PNG e o JSON diretamente na thread de background (Image é thread-safe!)
	var img_rg := Image.new()
	var img_vest := Image.new()
	var img_hist := Image.new()
	var img_ficha := Image.new()
	
	img_rg.load(pasta_documentos.path_join("1_documento_identidade.png"))
	img_vest.load(pasta_documentos.path_join("2_convocacao_vestibular.png"))
	img_hist.load(pasta_documentos.path_join("3_historico_ensino_medio.png"))
	img_ficha.load(pasta_documentos.path_join("4_ficha_requerimento.png"))
	
	var dados_json: Dictionary = {}
	var json_path := pasta_documentos.path_join("dados_candidato.json")
	if FileAccess.file_exists(json_path):
		var texto := FileAccess.get_file_as_string(json_path)
		var parsed = JSON.parse_string(texto)
		if parsed is Dictionary:
			dados_json = parsed
	
	var pacote := {
		"id": String(dados_json.get("personagem_id", id_char)),
		"dados": dados_json,
		"img_rg": img_rg,
		"img_vest": img_vest,
		"img_hist": img_hist,
		"img_ficha": img_ficha,
	}
	
	call_deferred("_ao_terminar_precarregamento", pacote)


func _ao_terminar_precarregamento(pacote: Dictionary) -> void:
	gerando_em_background = false
	
	# Converte os objetos Image em ImageTexture na main thread (instantâneo, < 1ms)
	pacote["tex_rg"] = ImageTexture.create_from_image(pacote["img_rg"]) if not pacote["img_rg"].is_empty() else null
	pacote["tex_vest"] = ImageTexture.create_from_image(pacote["img_vest"]) if not pacote["img_vest"].is_empty() else null
	pacote["tex_hist"] = ImageTexture.create_from_image(pacote["img_hist"]) if not pacote["img_hist"].is_empty() else null
	pacote["tex_ficha"] = ImageTexture.create_from_image(pacote["img_ficha"]) if not pacote["img_ficha"].is_empty() else null
	
	fila_prontos.append(pacote)
	
	# Se o jogador clicou muito rápido antes do buffer terminar, exibe o candidato imediatamente agora
	if aguardando_buffer_para_entrar:
		aguardando_buffer_para_entrar = false
		_mostrar_candidato_do_buffer()
	elif fila_prontos.size() < 2:
		# Mantém sempre até 2 candidatos prontos no buffer em background
		_disparar_precarregamento_background()


func _obter_posicao_slot_fila(indice: int) -> Vector2:
	var tela := get_viewport_rect().size
	var base_x := tela.x * 0.42
	var base_y := tela.y * 0.20
	var espacamento_x := tela.x * 0.043
	var variacao_y := float((indice % 2) * 3 - 1)
	return Vector2(base_x - (indice * espacamento_x), base_y + variacao_y)


func _criar_bonequinho() -> Control:
	var b := Control.new()
	b.set_script(SCRIPT_BONEQUINHO)
	var fator := clampf(get_viewport_rect().size.x / 1152.0, 1.0, 2.0)
	b.scale = Vector2(fator, fator)
	fila_externa.add_child(b)
	return b


func _inicializar_fila_externa() -> void:
	for b in bonecos_fila:
		if is_instance_valid(b):
			b.queue_free()
	bonecos_fila.clear()
	
	for i in range(mini(tamanho_fila, CANDIDATOS_POR_TURNO)):
		var b := _criar_bonequinho()
		b.position = _obter_posicao_slot_fila(i)
		bonecos_fila.append(b)


func _on_btn_proximo_pressed() -> void:
	chamar_proximo_candidato()


func _unhandled_key_input(event: InputEvent) -> void:
	if is_instance_valid(carimbo_selecionado) and not sobreposicao.visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_limpar_selecao_carimbo()


func _selecionar_carimbo(ferramenta: Control) -> void:
	if em_transicao or sobreposicao.visible or not btn_carimbos.button_pressed:
		return
	if not ferramenta.disponivel or not is_instance_valid(ficha_atual):
		return

	if carimbo_selecionado == ferramenta:
		_limpar_selecao_carimbo()
		return

	if is_instance_valid(carimbo_selecionado):
		carimbo_selecionado.definir_selecionado(false)
	carimbo_selecionado = ferramenta
	ferramenta.definir_selecionado(true)
	instrucao_carimbos.text = "Clique na ficha"
	ficha_atual.move_to_front()
	_desobstruir_alvo_carimbo()
	ficha_atual.selecionar_carimbo(ferramenta)


func _desobstruir_alvo_carimbo() -> void:
	var alvo: Rect2 = ficha_atual.alvo_carimbo.get_global_rect()
	var gaveta := area_carimbos.get_global_rect()
	if not alvo.intersects(gaveta):
		return

	var tela := get_viewport_rect().size
	var esquerda := gaveta.position.x - alvo.size.x - 10.0
	var abaixo := gaveta.end.y + 10.0
	if esquerda >= tela.x * 0.317:
		ficha_atual.position.x += esquerda - alvo.position.x
	elif abaixo + alvo.size.y <= tela.y - 8.0:
		ficha_atual.position.y += abaixo - alvo.position.y


func _limpar_selecao_carimbo() -> void:
	if is_instance_valid(carimbo_selecionado):
		carimbo_selecionado.definir_selecionado(false)
	carimbo_selecionado = null
	instrucao_carimbos.text = "Clique num carimbo"
	if is_instance_valid(ficha_atual):
		ficha_atual.selecionar_carimbo(null)


func _alternar_carimbos(abertos: bool) -> void:
	if sobreposicao.visible:
		btn_carimbos.set_pressed_no_signal(not abertos)
		return

	sons.tocar(&"gaveta_abrir" if abertos else &"gaveta_fechar")
	if animacao_carimbos:
		animacao_carimbos.kill()
	btn_carimbos.tooltip_text = "Recolher carimbos" if abertos else "Mostrar carimbos"
	painel_decisao.show()
	var destino := 0.0 if abertos else area_carimbos.size.x
	animacao_carimbos = painel_decisao.create_tween()
	animacao_carimbos.tween_property(painel_decisao, "position:x", destino, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if not abertos:
		_limpar_selecao_carimbo()
		animacao_carimbos.tween_callback(painel_decisao.hide)


func chamar_proximo_candidato() -> void:
	if em_transicao or sobreposicao.visible or (tem_candidato_no_guiche and not decisao_registrada):
		return

	if atendidos < CANDIDATOS_POR_TURNO:
		sons.chamar_proximo()
	em_transicao = true
	btn_proximo.disabled = true
	btn_carimbos.button_pressed = false
	dica_turno.hide()
	
	if tem_candidato_no_guiche:
		_recolher_documentos_e_sair_candidato()
	else:
		_avancar_fila_e_entrar_novo()


func _registrar_decisao(aprovado: bool) -> void:
	if em_transicao or sobreposicao.visible or not btn_carimbos.button_pressed:
		return
	if not tem_candidato_no_guiche or decisao_registrada:
		return

	decisao_registrada = true
	sons.tocar(&"carimbo")
	atendidos += 1
	progresso_turno.text = "Atendidos %d/%d" % [atendidos, CANDIDATOS_POR_TURNO]
	dica_turno.hide()
	carimbo_aprovar.definir_disponivel(false)
	carimbo_reprovar.definir_disponivel(false)
	_limpar_selecao_carimbo()
	if is_instance_valid(ficha_atual):
		ficha_atual.carimbar(aprovado)
		ficha_atual.move_to_front()
	_animar_reacao_candidato(aprovado)

	var tem_fraude: Variant = dados_candidato_atual.get("tem_fraude")
	if tem_fraude is bool:
		avaliados += 1
		if aprovado != tem_fraude:
			acertos += 1
		else:
			_mostrar_aviso_erro(_obter_motivo_erro(aprovado))


func _obter_motivo_erro(aprovado: bool) -> String:
	if not aprovado:
		return "Documentação estava regular."

	var tipo := String(dados_candidato_atual.get("tipo_fraude", ""))
	if MOTIVOS_FRAUDE.has(tipo):
		return MOTIVOS_FRAUDE[tipo]

	var descricao := String(dados_candidato_atual.get("descricao_fraude", ""))
	var desc_lower := descricao.to_lower()
	if desc_lower.contains("foto"):
		return MOTIVOS_FRAUDE["rg_foto_divergente"]
	if desc_lower.contains("nome no rg"):
		return MOTIVOS_FRAUDE["rg_nome_divergente"]
	if desc_lower.contains("identidade adulterada"):
		return MOTIVOS_FRAUDE["rg_tachado"]
	if desc_lower.contains("identidade vencida"):
		return MOTIVOS_FRAUDE["rg_vencido"]
	if desc_lower.contains("status original"):
		return MOTIVOS_FRAUDE["vestibular_tachado"]
	if desc_lower.contains("não convocado"):
		return MOTIVOS_FRAUDE["vestibular_reprovado"]
	if desc_lower.contains("nota insuficiente"):
		return MOTIVOS_FRAUDE["vestibular_nota_tachada"]
	if desc_lower.contains("nota de corte"):
		return MOTIVOS_FRAUDE["vestibular_nota_baixa"]
	if desc_lower.contains("requerendo matrícula"):
		return MOTIVOS_FRAUDE["vestibular_curso_divergente"]
	if desc_lower.contains("turno"):
		return MOTIVOS_FRAUDE["vestibular_turno_divergente"]
	if desc_lower.contains("disciplina"):
		return MOTIVOS_FRAUDE["historico_tachado"]
	if desc_lower.contains("ano de conclusão"):
		return MOTIVOS_FRAUDE["historico_ano_tachado"]
	if desc_lower.contains("carimbo"):
		return MOTIVOS_FRAUDE["historico_sem_carimbo"]
	if desc_lower.contains("ensino médio"):
		return MOTIVOS_FRAUDE["ensino_medio_incompleto"]

	if not descricao.is_empty() and not descricao.begins_with("Nenhuma"):
		return descricao
	return "Irregularidade nos documentos."


func _mostrar_aviso_erro(motivo: String) -> void:
	_ocultar_aviso_erro()
	sons.tocar(&"decisao_incorreta")
	motivo_erro.text = motivo
	var tela := get_viewport_rect().size
	var largura := clampf(tela.x * 0.30, 240.0, 340.0)
	aviso_erro.custom_minimum_size = Vector2(largura, 0.0)
	aviso_erro.size = Vector2(largura, 0.0)
	aviso_erro.modulate.a = 0.0
	aviso_erro.show()

	await get_tree().process_frame
	if not aviso_erro.visible:
		return

	aviso_erro.reset_size()
	var min_x := 8.0 - grade_balcao.position.x
	var max_x := tela.x * 0.317 - 8.0 - aviso_erro.size.x - grade_balcao.position.x
	var pos_x := clampf(-aviso_erro.size.x * 0.5, min_x, maxf(min_x, max_x))
	var destino_y := tela.y * 0.882 - grade_balcao.position.y - aviso_erro.size.y
	aviso_erro.position = Vector2(pos_x, destino_y + 42.0)

	animacao_aviso = aviso_erro.create_tween()
	animacao_aviso.tween_property(aviso_erro, "position:y", destino_y, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	animacao_aviso.parallel().tween_property(aviso_erro, "modulate:a", 1.0, 0.16)


func _ocultar_aviso_erro() -> void:
	if animacao_aviso:
		animacao_aviso.kill()
		animacao_aviso = null
	aviso_erro.hide()


func _animar_reacao_candidato(aprovado: bool) -> void:
	sons.tocar_reacao(aprovado, candidato_atual_id)
	em_transicao = true
	definir_expressao_candidato(Expressao.SURPRESO)
	fala_candidato.modulate.a = 0.0

	var repouso := pessoa_sprite.position
	pessoa_sprite.pivot_offset = pessoa_sprite.size * Vector2(0.5, 0.9)
	var reacao := create_tween()
	reacao.tween_property(fala_candidato, "modulate:a", 1.0, 0.16)
	if aprovado:
		fala_candidato.text = "Consegui! Que alívio!"
		var altura_salto := janela_guiche.size.y * 0.08
		reacao.parallel().tween_property(pessoa_sprite, "position:y", repouso.y - altura_salto, 0.20).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		reacao.tween_callback(definir_expressao_candidato.bind(Expressao.FELIZ))
		reacao.tween_property(pessoa_sprite, "position:y", repouso.y, 0.25).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	elif randi_range(0, 1) == 0:
		fala_candidato.text = "Poxa... eu queria tanto essa vaga."
		var descida := janela_guiche.size.y * 0.05
		reacao.parallel().tween_property(pessoa_sprite, "position:y", repouso.y + descida, 0.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		reacao.parallel().tween_property(pessoa_sprite, "scale:y", 0.88, 0.35)
		reacao.parallel().tween_property(pessoa_sprite, "rotation", 0.06, 0.35)
	else:
		fala_candidato.text = "Como assim? Tem certeza?"
		var recuo := janela_guiche.size.x * 0.06
		reacao.parallel().tween_property(pessoa_sprite, "position:x", repouso.x - recuo, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		reacao.parallel().tween_property(pessoa_sprite, "rotation", -0.12, 0.18)
		reacao.tween_callback(definir_expressao_candidato.bind(Expressao.BRAVO))
		reacao.tween_property(pessoa_sprite, "position:x", repouso.x, 0.24).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		reacao.parallel().tween_property(pessoa_sprite, "rotation", 0.0, 0.24)
	fala_candidato.show()
	reacao.tween_interval(0.35)
	reacao.tween_callback(func():
		em_transicao = false
		if atendidos == CANDIDATOS_POR_TURNO:
			btn_proximo.text = "RESUMO"
		btn_proximo.disabled = false
	)


func _recolher_documentos_e_sair_candidato() -> void:
	_ocultar_aviso_erro()
	fala_candidato.hide()
	var tela := get_viewport_rect().size
	var pos_fresta := tela * pos_fresta_relativa
	
	for filho in area_documentos.get_children():
		filho.bloquear_interacao()
		var t_doc := create_tween()
		t_doc.tween_property(filho, "position", pos_fresta, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t_doc.parallel().tween_property(filho, "modulate:a", 0.0, 0.25)
		t_doc.tween_callback(filho.queue_free)
	
	var larg_janela := janela_guiche.size.x
	var pos_saida_x := larg_janela + 30.0
	var pos_y_base := pessoa_sprite.position.y
	var duracao_saida := 0.55
	
	var tween_saida := create_tween()
	tween_saida.tween_property(pessoa_sprite, "position:x", pos_saida_x, duracao_saida).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	
	var tween_passos := create_tween()
	var tempo_passo := duracao_saida / 6.0
	for _p in range(3):
		tween_passos.tween_property(pessoa_sprite, "position:y", pos_y_base - 7.0, tempo_passo).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tween_passos.tween_property(pessoa_sprite, "position:y", pos_y_base, tempo_passo).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	
	_animar_silhueta_saindo_linha_amarela()
	
	tween_saida.tween_callback(func():
		pessoa_sprite.visible = false
		tem_candidato_no_guiche = false
		if atendidos == CANDIDATOS_POR_TURNO:
			_ocultar_aviso_erro()
			sons.encerrar_ambiente()
			sons.tocar(&"resumo")
			sobreposicao.mostrar_resumo(atendidos, acertos, avaliados)
		else:
			_avancar_fila_e_entrar_novo()
	)


func _animar_silhueta_saindo_linha_amarela() -> void:
	var tela := get_viewport_rect().size
	var b_saindo := _criar_bonequinho()
	b_saindo.position = Vector2(tela.x * 0.565, tela.y * 0.105)
	b_saindo.modulate.a = 0.0
	b_saindo.caminhando = true
	
	var t := create_tween()
	t.tween_property(b_saindo, "modulate:a", 1.0, 0.12)
	t.parallel().tween_property(b_saindo, "position", Vector2(tela.x * 0.580, tela.y * 0.210), 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(b_saindo, "position", Vector2(tela.x * 0.820, tela.y * 0.220), 0.85).set_trans(Tween.TRANS_LINEAR)
	t.tween_property(b_saindo, "position", Vector2(tela.x * 0.915, tela.y * 0.165), 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(b_saindo, "modulate:a", 0.0, 0.35).set_delay(0.1)
	t.tween_callback(b_saindo.queue_free)


func _avancar_fila_e_entrar_novo() -> void:
	var tela := get_viewport_rect().size
	
	if bonecos_fila.size() > 0:
		var primeiro: Control = bonecos_fila.pop_front()
		primeiro.caminhando = true
		var t_entrar := create_tween()
		t_entrar.tween_property(primeiro, "position", Vector2(tela.x * 0.515, tela.y * 0.195), 0.30).set_trans(Tween.TRANS_LINEAR)
		t_entrar.tween_property(primeiro, "position", Vector2(tela.x * 0.530, tela.y * 0.105), 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t_entrar.parallel().tween_property(primeiro, "modulate:a", 0.0, 0.22).set_delay(0.06)
		t_entrar.tween_callback(primeiro.queue_free)
	
	if bonecos_fila.size() < mini(tamanho_fila, CANDIDATOS_POR_TURNO - atendidos - 1):
		var novo_boneco := _criar_bonequinho()
		novo_boneco.position = _obter_posicao_slot_fila(bonecos_fila.size())
		bonecos_fila.append(novo_boneco)
	
	for i in range(bonecos_fila.size()):
		var b: Control = bonecos_fila[i]
		var pos_alvo := _obter_posicao_slot_fila(i)
		var atraso := i * 0.04
		var t_fila := create_tween()
		if atraso > 0.0:
			t_fila.tween_interval(atraso)
		t_fila.tween_callback(func(): b.caminhando = true)
		t_fila.tween_property(b, "position", pos_alvo, 0.38).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t_fila.tween_callback(func(): b.caminhando = false)
	
	var timer_entrada := get_tree().create_timer(0.48)
	timer_entrada.timeout.connect(_entrar_candidato_na_janela)


func _carregar_textura_png(caminho: String) -> Texture2D:
	var img := Image.new()
	var err := img.load(ProjectSettings.globalize_path(caminho))
	if err == OK:
		return ImageTexture.create_from_image(img)
	if ResourceLoader.exists(caminho):
		return load(caminho) as Texture2D
	return null


func definir_expressao_candidato(expressao: Expressao) -> bool:
	if candidato_atual_id == "":
		return false
	var nome_arquivo := "sprite_%02d.png" % expressao
	var caminho := "res://assets/personagens/" + candidato_atual_id + "/" + nome_arquivo
	var tex := _carregar_textura_png(caminho)
	if not tex:
		return false
	pessoa_sprite.texture = tex
	return true


func _entrar_candidato_na_janela() -> void:
	if fila_prontos.is_empty():
		# Caso o jogador tenha clicado nos primeiros milissegundos após abrir a cena, aguarda o thread terminar
		aguardando_buffer_para_entrar = true
		_disparar_precarregamento_background()
		return
	
	_mostrar_candidato_do_buffer()


func _mostrar_candidato_do_buffer() -> void:
	_ocultar_aviso_erro()
	var pacote: Dictionary = fila_prontos.pop_front()
	candidato_atual_id = pacote["id"]
	dados_candidato_atual = pacote["dados"]
	tem_candidato_no_guiche = true
	decisao_registrada = false
	ficha_atual = null
	
	# Assim que a pessoa atual entra no guichê, já dispara em background o carregamento da próxima!
	_disparar_precarregamento_background()
	
	var expressao := Expressao.FELIZ if randi_range(0, 1) == 0 else Expressao.BRAVO
	if definir_expressao_candidato(expressao):
		pessoa_sprite.scale = Vector2.ONE
		pessoa_sprite.rotation = 0.0
		pessoa_sprite.visible = true
		
		var larg_janela := janela_guiche.size.x
		var alt_janela := janela_guiche.size.y
		var pos_final_x := larg_janela * 0.20
		var pos_final_y := alt_janela * 0.05
		var larg_pessoa := larg_janela * 0.60
		
		var pos_inicial_x := -larg_pessoa - 20.0
		pessoa_sprite.position = Vector2(pos_inicial_x, pos_final_y)
		
		var duracao_entrada := 0.65
		var tween_pessoa := create_tween()
		tween_pessoa.tween_property(pessoa_sprite, "position:x", pos_final_x, duracao_entrada).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		
		var tween_passos := create_tween()
		var tempo_passo := duracao_entrada / 6.0
		for _p in range(3):
			tween_passos.tween_property(pessoa_sprite, "position:y", pos_final_y - 7.0, tempo_passo).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			tween_passos.tween_property(pessoa_sprite, "position:y", pos_final_y, tempo_passo).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		
		tween_pessoa.tween_callback(_entregar_documentos.bind(pacote))
	else:
		_entregar_documentos(pacote)


func _entregar_documentos(pacote: Dictionary) -> void:
	var tela := get_viewport_rect().size
	var pos_fresta := tela * pos_fresta_relativa
	var pos_bandeja := tela * pos_bandeja_relativa
	var pos_ficha := tela * pos_ficha_relativa
	
	var docs_candidato := [
		{"tex": pacote.get("tex_rg"), "tipo": "rg"},
		{"tex": pacote.get("tex_vest"), "tipo": "vestibular"},
		{"tex": pacote.get("tex_hist"), "tipo": "historico"},
	]
	
	for i in range(docs_candidato.size()):
		var info: Dictionary = docs_candidato[i]
		var tex: Texture2D = info["tex"]
		if tex:
			var doc := CENA_DOCUMENTO.instantiate()
			area_documentos.add_child(doc)
			doc.ampliacao_solicitada.connect(_ampliar_documento)
			doc.area_de_trabalho_alterada.connect(sons.tocar.bind(&"papel_deslizar"))
			var desvio_destino := Vector2(i * 22.0, i * 6.0)
			doc.configurar(tex, info["tipo"], pos_fresta, false)
			doc.animar_chegada(pos_fresta, pos_bandeja + desvio_destino, i * 0.12, 0.35)
	
	var tex_ficha: Texture2D = pacote.get("tex_ficha")
	if tex_ficha:
		var doc_ficha := CENA_DOCUMENTO.instantiate()
		area_documentos.add_child(doc_ficha)
		doc_ficha.ampliacao_solicitada.connect(_ampliar_documento)
		doc_ficha.area_de_trabalho_alterada.connect(sons.tocar.bind(&"papel_deslizar"))
		doc_ficha.carimbo_solicitado.connect(_registrar_decisao)
		ficha_atual = doc_ficha
		var origem_ficha := Vector2(pos_ficha.x, tela.y + 50.0)
		doc_ficha.configurar(tex_ficha, "ficha", origem_ficha, true)
		doc_ficha.animar_chegada(origem_ficha, pos_ficha, 0.15, 0.45)
	
	var timer := get_tree().create_timer(0.6)
	timer.timeout.connect(func():
		em_transicao = false
		carimbo_aprovar.definir_disponivel(true)
		carimbo_reprovar.definir_disponivel(true)
		if atendidos == 0:
			_atualizar_dica_primeiro_candidato()
	)


func _ampliar_documento(documento) -> void:
	if em_transicao or sobreposicao.visible:
		return

	sobreposicao.mostrar_documento(documento)
	if atendidos == 0:
		documentos_consultados[documento.tipo_documento] = true
		_atualizar_dica_primeiro_candidato()


func _atualizar_dica_primeiro_candidato() -> void:
	dica_turno.show()
	for tipo in DICAS_DOCUMENTOS:
		if not documentos_consultados.has(tipo):
			dica_turno.text = DICAS_DOCUMENTOS[tipo]
			return
	dica_turno.text = "Abra a gaveta pela seta à direita. Clique num carimbo e depois no espaço destacado na ficha."

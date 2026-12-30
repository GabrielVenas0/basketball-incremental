--!strict
-- Opções do jogador: cada chave é o atributo do Player lido pelos controllers e o campo salvo no perfil.
-- O valor é o padrão e também define o tipo aceito pelo servidor. Números vão de 0 a 1

local Public: { [string]: boolean | number } = {
  CutscenesEnabled = true, -- zoom nos efeitos Rainbow e Cosmic (ver AnnouncementsConfig)
  ScreenShakeEnabled = true,
  AnnouncementsEnabled = true, -- avisos de efeitos raros no chat
  FewerBalls = false,
  AutoShootEnabled = true, -- só tem efeito depois de liberar o Auto Shoot na UpgradeTree
  SfxVolume = 1,
}

return Public

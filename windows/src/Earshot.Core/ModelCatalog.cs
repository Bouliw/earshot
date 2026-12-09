namespace Earshot.Core;

/// <summary>A model file Earshot downloads the first time it needs it. <see cref="Bytes"/> is the exact size served,
/// checked once the download ends so a cut connection never leaves a broken model behind. <see cref="Sha256"/>, when
/// set, is the file's SHA-256 in lowercase hex, checked too: a file swapped on the server is refused before native
/// code reads it.</summary>
public sealed record ModelFile(string Id, string Label, string FileName, string Url, long Bytes, string? Sha256 = null)
{
    public string SizeText => Bytes >= 1_000_000_000 ? $"{Bytes / 1e9:0.0} GB" : $"{Math.Max(1, Bytes / 1_000_000)} MB";
}

public static class ModelCatalog
{
    /// <summary>%LOCALAPPDATA%\Earshot\Models</summary>
    public static string Folder =>
        Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Earshot", "Models");

    // Pinned to a commit of each repository: a file changed there is not picked up unnoticed, and its SHA-256 is checked.
    const string WhisperBase = "https://huggingface.co/ggerganov/whisper.cpp/resolve/5359861c739e955e79d9a303bcbc70fb988958b1/";

    /// <summary>Whisper models in ggml format, best first. large-v3-turbo is the default: near large-v3 quality at a
    /// fraction of the cost.</summary>
    public static readonly IReadOnlyList<ModelFile> Whisper = new[]
    {
        new ModelFile("large-v3-turbo", "Large v3 Turbo", "ggml-large-v3-turbo.bin", WhisperBase + "ggml-large-v3-turbo.bin", 1_624_555_275,
            "1fc70f774d38eb169993ac391eea357ef47c88757ef72ee5943879b7e8e2bc69"),
        new ModelFile("large-v3-turbo-q5_0", "Large v3 Turbo (compact)", "ggml-large-v3-turbo-q5_0.bin", WhisperBase + "ggml-large-v3-turbo-q5_0.bin", 574_041_195,
            "394221709cd5ad1f40c46e6031ca61bce88931e6e088c188294c6d5a55ffa7e2"),
        new ModelFile("small", "Small", "ggml-small.bin", WhisperBase + "ggml-small.bin", 487_601_967,
            "1be3a9b2063867b937e64e2ec7483364a79917e157fa98c5d94b5c1fffea987b"),
        new ModelFile("base", "Base", "ggml-base.bin", WhisperBase + "ggml-base.bin", 147_951_465,
            "60ed5bc3dd14eea856493d334349b405782ddcaf0028d4b5df4088345fba2efe"),
    };

    public const string DefaultWhisper = "large-v3-turbo";

    public static ModelFile WhisperModel(string? id) => Whisper.FirstOrDefault(m => m.Id == id) ?? Whisper[0];

    /// <summary>Silero's voice activity model, in the ONNX form sherpa-onnx runs.</summary>
    public static readonly ModelFile VoiceActivity = new("silero-vad", "Silero VAD", "silero_vad.onnx",
        "https://github.com/k2-fsa/sherpa-onnx/releases/download/asr-models/silero_vad.onnx", 643_854,
        "9e2449e1087496d8d4caba907f23e0bd3f78d91fa552479bb9c23ac09cbb1fd6");

    /// <summary>pyannote's speaker segmentation 3.0, exported for sherpa-onnx.</summary>
    public static readonly ModelFile Segmentation = new("pyannote-segmentation", "pyannote segmentation 3.0", "pyannote-segmentation-3-0.onnx",
        "https://huggingface.co/csukuangfj/sherpa-onnx-pyannote-segmentation-3-0/resolve/9403a6902bb58e3d5ae8c7e77c3422de279db2e0/model.onnx", 5_992_913,
        "220ad67ca923bef2fa91f2390c786097bf305bceb5e261d4af67b38e938e1079");

    /// <summary>Speaker embeddings (3D-Speaker ERes2Net), which tell one voice from another.</summary>
    public static readonly ModelFile Embedding = new("speaker-embedding", "3D-Speaker ERes2Net", "3dspeaker_speech_eres2net_base_sv_zh-cn_3dspeaker_16k.onnx",
        "https://github.com/k2-fsa/sherpa-onnx/releases/download/speaker-recongition-models/3dspeaker_speech_eres2net_base_sv_zh-cn_3dspeaker_16k.onnx", 39_593_762,
        "f1ee61be04000b50392a63442e5dd9feaea7e81dddd494d3647cf1c3d88a1498");

    const string QwenBase = "https://huggingface.co/Qwen/";

    /// <summary>Language models for the summary (Qwen3, Apache 2.0, in GGUF for llama.cpp), smallest first. Bigger
    /// writes better summaries but takes longer on the CPU.</summary>
    public static readonly IReadOnlyList<ModelFile> SummaryModels = new[]
    {
        new ModelFile("small", "Qwen3 1.7B", "Qwen3-1.7B-Q8_0.gguf", QwenBase + "Qwen3-1.7B-GGUF/resolve/90862c4b9d2787eaed51d12237eafdfe7c5f6077/Qwen3-1.7B-Q8_0.gguf", 1_834_426_016,
            "061b54daade076b5d3362dac252678d17da8c68f07560be70818cace6590cb1a"),
        new ModelFile("medium", "Qwen3 4B", "Qwen3-4B-Q4_K_M.gguf", QwenBase + "Qwen3-4B-GGUF/resolve/bc640142c66e1fdd12af0bd68f40445458f3869b/Qwen3-4B-Q4_K_M.gguf", 2_497_280_256,
            "7485fe6f11af29433bc51cab58009521f205840f5b4ae3a32fa7f92e8534fdf5"),
        new ModelFile("large", "Qwen3 8B", "Qwen3-8B-Q4_K_M.gguf", QwenBase + "Qwen3-8B-GGUF/resolve/7c41481f57cb95916b40956ab2f0b139b296d974/Qwen3-8B-Q4_K_M.gguf", 5_027_783_488,
            "d98cdcbd03e17ce47681435b5150e34c1417f50b5c0019dd560e4882c5745785"),
        new ModelFile("xlarge", "Qwen3 14B", "Qwen3-14B-Q4_K_M.gguf", QwenBase + "Qwen3-14B-GGUF/resolve/530227a7d994db8eca5ab5ced2fb692b614357fd/Qwen3-14B-Q4_K_M.gguf", 9_001_752_960,
            "500a8806e85ee9c83f3ae08420295592451379b4f8cf2d0f41c15dffeb6b81f0"),
    };

    public const string DefaultSummary = "medium";

    public static ModelFile SummaryModel(string? id) => SummaryModels.FirstOrDefault(m => m.Id == id) ?? SummaryModels[1];

    public static string PathOf(ModelFile model, string? folder = null) => System.IO.Path.Combine(folder ?? Folder, model.FileName);

    /// <summary>On disk and complete.</summary>
    public static bool IsReady(ModelFile model, string? folder = null)
    {
        var file = new FileInfo(PathOf(model, folder));
        return file.Exists && file.Length == model.Bytes;
    }
}

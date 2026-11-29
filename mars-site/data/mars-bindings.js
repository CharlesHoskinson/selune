// Positions of covers clauses in the published obligations.mars files.
// Match both the source UUID and the statement digest before reporting a row.
export const SOURCE_BINDINGS = {
  token_escrow: [
    { row: "Conservation", uid: "96e708c6-1190-4f00-b2f9-90f1dcf85f96",
      digest: "sha256-ears-utf8-v1:a51aa484d29771291ffc32d175fc77ee086401e95f761b2f2b5fe2c608f02053", line: 123, col: 3 },
    { row: "Conservation", uid: "97493ae6-eddb-44eb-a0ae-95a3230589d2",
      digest: "sha256-ears-utf8-v1:ee62d638bde380c79cbfc24024da7536be3af992118ba929d5bc764d5424917b", line: 124, col: 3 },
    { row: "NoOverdraft", uid: "d5ce0655-692c-4c1f-a255-61bd0312e4e2",
      digest: "sha256-ears-utf8-v1:7e8bb841e0dbfdac969e7af3b00abd4fd65f7c22dff21e0880261bd58af6235b", line: 134, col: 3 },
    { row: "NoOverdraft", uid: "06e62b38-9336-4e8f-bb29-01874574c24b",
      digest: "sha256-ears-utf8-v1:6bf6943efecd3abd407c15b966705bfe2260a69cf8245954af871b11cd603060", line: 135, col: 3 },
    { row: "DeliveryReceipt", uid: "f699dbee-ff94-4bbc-a91f-7d753c8ede20",
      digest: "sha256-ears-utf8-v1:2502fb9bb7adc84317afd7cb92e579c13b952cff0acaee7eb210e4bbb380cf9d", line: 145, col: 3 },
    { row: "CombinedSafety", uid: "deb039ae-2c92-43f1-8f43-e03ae7ec0c41",
      digest: "sha256-ears-utf8-v1:8d97805747e18559dbbc7ba0365defd5f354c7a686fb49f618cba4f034e3907f", line: 155, col: 3 },
    { row: "Debit", uid: "ddf5c076-b4ec-46f4-8caa-659763e00abe",
      digest: "sha256-ears-utf8-v1:13bebbf8f378159baf4556d69aff02b8507f3c51e379d004d02565985bfbfaa8", line: 170, col: 3 },
    { row: "JournalMonotone", uid: "63e66275-4a4e-428e-9842-7cdbc48884fd",
      digest: "sha256-ears-utf8-v1:8e9b131ae6f0f50ab03a34e4612c4790f45512c3aa7a8bd82c6d438456b8ee3f", line: 184, col: 3 },
    { row: "JournalReplay", uid: "60e1e6dc-052c-44db-81ed-d1b65f352a70",
      digest: "sha256-ears-utf8-v1:22ba8a7e7b2e9c657fb92a0e025e9297214a25077fda97d4077b1b799be7f3eb", line: 198, col: 3 },
    { row: "JournalReorder", uid: "00cbb7b4-e37b-4eee-bd7c-7558b660df7b",
      digest: "sha256-ears-utf8-v1:b7d20eb2fb18623103f469455ad813c7b3e68a33d02e8f3e304d0714c1d41a67", line: 213, col: 3 },
  ],
  selune_commit_queue: [
    { row: "QueueImplementation", uid: "30bdfc02-3a3f-42da-bcb7-0e076d2ef267",
      digest: "sha256-ears-utf8-v1:4de0acdf21343b3880428661d06943a6f094c6a54367ae5fa2ece910fdf6ccc7", line: 181, col: 3 },
  ],
};

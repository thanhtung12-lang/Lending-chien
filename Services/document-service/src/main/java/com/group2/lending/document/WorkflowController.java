
package com.group2.lending.document;

import com.group2.lending.document.common.GenericJdbcRepository;
import com.group2.lending.document.common.ValidationSupport;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;
import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.*;

@RestController
@RequestMapping("/api/v1")
public class WorkflowController {
    private static final String SCHEMA = "document_svc";
    private static final String TABLE = "documents";
    private final GenericJdbcRepository repo;
    public WorkflowController(GenericJdbcRepository repo) { this.repo = repo; }

    @GetMapping("/documents") public List<Map<String,Object>> all() { return repo.findAll(SCHEMA, TABLE); }
    @GetMapping("/documents/{id}") public Map<String,Object> one(@PathVariable UUID id) { return repo.findById(SCHEMA, TABLE, id); }
    @PostMapping("/documents") @ResponseStatus(HttpStatus.CREATED) public Map<String,Object> create(@RequestBody Map<String,Object> body) { ValidationSupport.body(body); ValidationSupport.require(body,"customer_id"); body.putIfAbsent("document_type","NATIONAL_ID"); body.putIfAbsent("document_name", body.getOrDefault("document_type","Demo document")); body.putIfAbsent("status","UPLOADED"); return repo.create(SCHEMA, TABLE, body); }
    @PutMapping("/documents/{id}") public Map<String,Object> update(@PathVariable UUID id, @RequestBody Map<String,Object> body) { return repo.update(SCHEMA, TABLE, id, body); }
    @DeleteMapping("/documents/{id}") @ResponseStatus(HttpStatus.NO_CONTENT) public void delete(@PathVariable UUID id) { repo.delete(SCHEMA, TABLE, id); }

    
    // ── document_files ──────────────────────────────────────────────────────
    @GetMapping("/documents/{id}/files")
    public List<Map<String,Object>> listFiles(@PathVariable UUID id) {
        one(id);
        return repo.query("select * from document_svc.document_files where document_id=? order by uploaded_at desc", id);
    }
    @PostMapping("/documents/{id}/files")
    @ResponseStatus(HttpStatus.CREATED)
    public Map<String,Object> addFile(@PathVariable UUID id, @RequestBody Map<String,Object> body) {
        one(id);
        ValidationSupport.body(body);
        ValidationSupport.require(body, "file_name");
        ValidationSupport.require(body, "file_url");
        body.putIfAbsent("mime_type", "application/pdf");
        body.putIfAbsent("file_size", 1024);
        body.putIfAbsent("storage_provider", "LOCAL");
        body.putIfAbsent("uploaded_by", "demo-user");
        return repo.execute("insert into document_svc.document_files(document_id,file_name,file_url,mime_type,file_size,storage_provider,uploaded_by) values (?,?,?,?,?,?,?) returning *",
            id, body.get("file_name"), body.get("file_url"), body.get("mime_type"),
            body.get("file_size"), body.get("storage_provider"), body.get("uploaded_by"));
    }
    @PutMapping("/document-files/{id}")
    public Map<String,Object> updateFile(@PathVariable UUID id, @RequestBody Map<String,Object> body) {
        return repo.update("document_svc", "document_files", id, body);
    }
    @DeleteMapping("/document-files/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void deleteFile(@PathVariable UUID id) { repo.delete("document_svc", "document_files", id); }

    // ── document_ocr_results ────────────────────────────────────────────────
    @GetMapping("/documents/{id}/ocr-results")
    public List<Map<String,Object>> listOcr(@PathVariable UUID id) {
        one(id);
        return repo.query("select * from document_svc.document_ocr_results where document_id=? order by created_at desc", id);
    }
    @PostMapping("/documents/{id}/ocr-results")
    @ResponseStatus(HttpStatus.CREATED)
    public Map<String,Object> addOcr(@PathVariable UUID id, @RequestBody(required=false) Map<String,Object> body) {
        one(id);
        if (body == null) body = new HashMap<>();
        body.putIfAbsent("ocr_provider", "MANUAL");
        body.putIfAbsent("ocr_text", "");
        body.putIfAbsent("confidence_score", 100);
        body.putIfAbsent("processed_at", java.sql.Timestamp.valueOf(java.time.LocalDateTime.now()));
        Map<String,Object> ocr = new java.util.LinkedHashMap<>();
        ocr.put("document_id", id.toString());
        ocr.put("ocr_text", body.get("ocr_text"));
        ocr.put("confidence_score", body.get("confidence_score"));
        ocr.put("ocr_provider", body.get("ocr_provider"));
        ocr.put("processed_at", body.get("processed_at"));
        return repo.create("document_svc", "document_ocr_results", ocr);
    }
    @PutMapping("/document-ocr-results/{id}")
    public Map<String,Object> updateOcr(@PathVariable UUID id, @RequestBody Map<String,Object> body) {
        return repo.update("document_svc", "document_ocr_results", id, body);
    }
    @DeleteMapping("/document-ocr-results/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void deleteOcr(@PathVariable UUID id) { repo.delete("document_svc", "document_ocr_results", id); }

    // ── document_verification ───────────────────────────────────────────────
    @GetMapping("/documents/{id}/verifications")
    public List<Map<String,Object>> listVerifications(@PathVariable UUID id) {
        one(id);
        return repo.query("select * from document_svc.document_verification where document_id=? order by verified_at desc", id);
    }
    @PostMapping("/documents/{id}/verify")
    @ResponseStatus(HttpStatus.CREATED)
    public Map<String,Object> verify(@PathVariable UUID id, @RequestBody(required=false) Map<String,Object> body) {
        if (body == null) body = new HashMap<>();
        String status = String.valueOf(body.getOrDefault("verification_status", "VERIFIED"));
        ValidationSupport.requireEnum("verification_status", status, "VERIFIED", "REJECTED");
        repo.update(SCHEMA, TABLE, id, new java.util.LinkedHashMap<>(Map.of("status", status)));
        return repo.execute("insert into document_svc.document_verification(document_id,verification_status,verified_by,verified_at,remarks,rejection_reason) values (?,?,?,?,?,?) returning *",
            id, status,
            body.getOrDefault("verified_by", "demo-verifier"),
            java.sql.Timestamp.valueOf(java.time.LocalDateTime.now()),
            body.getOrDefault("remarks", ""),
            body.getOrDefault("rejection_reason", ""));
    }
    @PutMapping("/document-verifications/{id}")
    public Map<String,Object> updateVerification(@PathVariable UUID id, @RequestBody Map<String,Object> body) {
        return repo.update("document_svc", "document_verification", id, body);
    }
    @DeleteMapping("/document-verifications/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void deleteVerification(@PathVariable UUID id) { repo.delete("document_svc", "document_verification", id); }


}

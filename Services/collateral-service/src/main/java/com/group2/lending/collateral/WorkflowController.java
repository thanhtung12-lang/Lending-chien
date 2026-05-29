package com.group2.lending.collateral;

import com.group2.lending.collateral.common.GenericJdbcRepository;
import com.group2.lending.collateral.common.ValidationSupport;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.*;

import java.math.BigDecimal;
import java.util.*;

@RestController
@RequestMapping("/api/v1")
public class WorkflowController {
    private static final String SCHEMA = "collateral_svc";
    private static final String TABLE = "collaterals";
    private final GenericJdbcRepository repo;

    public WorkflowController(GenericJdbcRepository repo) {
        this.repo = repo;
    }

    @GetMapping("/collaterals")
    public List<Map<String,Object>> all(@RequestParam(required=false) UUID applicationId,
                                         @RequestParam(required=false) UUID customerId,
                                         @RequestParam(required=false) String customerName) {
        if (applicationId != null) return repo.query("select * from collateral_svc.collaterals where application_id=? order by created_at desc", applicationId);
        if (customerId != null) return repo.query("select * from collateral_svc.collaterals where customer_id=? order by created_at desc", customerId);
        if (customerName != null && !customerName.isBlank()) return repo.query(
            "select c.* from collateral_svc.collaterals c join customer_svc.customers cu on cu.id = c.customer_id where cu.full_name ilike ? order by c.created_at desc",
            "%" + customerName + "%");
        return repo.findAll(SCHEMA, TABLE);
    }

    @GetMapping("/collaterals/{id}")
    public Map<String,Object> one(@PathVariable UUID id) {
        return repo.findById(SCHEMA, TABLE, id);
    }

    @PostMapping("/collaterals")
    @ResponseStatus(HttpStatus.CREATED)
    public Map<String,Object> create(@RequestBody Map<String,Object> body) {
        ValidationSupport.body(body);
        ValidationSupport.require(body,"customer_id");
        ValidationSupport.requirePositiveDecimal(body,"estimated_value");
        body.putIfAbsent("collateral_type", "REAL_ESTATE");
        body.putIfAbsent("collateral_name", "Demo collateral");
        body.putIfAbsent("estimated_value", new BigDecimal("150000000"));
        body.putIfAbsent("accepted_value", body.getOrDefault("estimated_value", new BigDecimal("150000000")));
        body.putIfAbsent("currency", "VND");
        body.putIfAbsent("status", "PENDING");
        return repo.create(SCHEMA, TABLE, body);
    }

    @PutMapping("/collaterals/{id}")
    public Map<String,Object> update(@PathVariable UUID id, @RequestBody Map<String,Object> body) {
        return repo.update(SCHEMA, TABLE, id, body);
    }

    @DeleteMapping("/collaterals/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void delete(@PathVariable UUID id) {
        repo.delete(SCHEMA, TABLE, id);
    }

    @GetMapping("/collaterals/{id}/owners")
    public List<Map<String,Object>> listOwners(@PathVariable UUID id) {
        one(id);
        return repo.query("select * from collateral_svc.collateral_owners where collateral_id=? order by created_at", id);
    }

    @PutMapping("/collateral-owners/{id}")
    public Map<String,Object> updateOwner(@PathVariable UUID id, @RequestBody Map<String,Object> body) {
        return repo.update("collateral_svc", "collateral_owners", id, body);
    }

    @DeleteMapping("/collateral-owners/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void deleteOwner(@PathVariable UUID id) {
        repo.delete("collateral_svc", "collateral_owners", id);
    }

    @PostMapping("/collaterals/{id}/owners")
    @ResponseStatus(HttpStatus.CREATED)
    public Map<String,Object> addOwner(@PathVariable UUID id, @RequestBody(required=false) Map<String,Object> body) {
        one(id);
        if (body == null) body = new HashMap<>();
        BigDecimal ratio = ValidationSupport.decimal(body.getOrDefault("ownership_ratio", "100.00"), "ownership_ratio");
        if (ratio.compareTo(BigDecimal.ZERO) <= 0 || ratio.compareTo(new BigDecimal("100.00")) > 0) ValidationSupport.bad("ownership_ratio must be between 0 and 100");
        return repo.execute("insert into collateral_svc.collateral_owners(collateral_id,owner_customer_id,owner_name,owner_national_id,ownership_ratio,relationship) values (?,?,?,?,?,?) returning *",
                id,
                body.get("owner_customer_id"),
                body.getOrDefault("owner_name", "Demo Owner"),
                body.getOrDefault("owner_national_id", "012345678901"),
                ratio,
                body.getOrDefault("relationship", "SELF"));
    }

    @GetMapping("/collaterals/{id}/valuations")
    public List<Map<String,Object>> listValuations(@PathVariable UUID id) {
        one(id);
        return repo.query("select * from collateral_svc.collateral_valuations where collateral_id=? order by created_at desc", id);
    }

    @PutMapping("/collateral-valuations/{id}")
    public Map<String,Object> updateValuation(@PathVariable UUID id, @RequestBody Map<String,Object> body) {
        return repo.update("collateral_svc", "collateral_valuations", id, body);
    }

    @DeleteMapping("/collateral-valuations/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void deleteValuation(@PathVariable UUID id) {
        repo.delete("collateral_svc", "collateral_valuations", id);
    }

    @PostMapping("/collaterals/{id}/valuations")
    @ResponseStatus(HttpStatus.CREATED)
    public Map<String,Object> addValuation(@PathVariable UUID id, @RequestBody(required=false) Map<String,Object> body) {
        one(id);
        if (body == null) body = new HashMap<>();
        BigDecimal marketValue = new BigDecimal(String.valueOf(body.getOrDefault("market_value", "150000000")));
        BigDecimal forcedSaleValue = new BigDecimal(String.valueOf(body.getOrDefault("forced_sale_value", "120000000")));
        if (marketValue.compareTo(BigDecimal.ZERO) <= 0 || forcedSaleValue.compareTo(BigDecimal.ZERO) <= 0) ValidationSupport.bad("valuation values must be > 0");
        if (forcedSaleValue.compareTo(marketValue) > 0) ValidationSupport.bad("forced_sale_value must be <= market_value");
        repo.update(SCHEMA, TABLE, id, new LinkedHashMap<>(Map.of("accepted_value", forcedSaleValue, "status", "VALUATED")));
        return repo.execute("insert into collateral_svc.collateral_valuations(collateral_id,valuation_provider,market_value,forced_sale_value,valuation_date,valuation_expiry_date,report_file_url) values (?,?,?,?,?,?,?) returning *",
                id,
                body.getOrDefault("valuation_provider", "DEMO_VALUATOR"),
                marketValue,
                forcedSaleValue,
                java.sql.Date.valueOf(String.valueOf(body.getOrDefault("valuation_date", java.time.LocalDate.now().toString()))),
                java.sql.Date.valueOf(String.valueOf(body.getOrDefault("valuation_expiry_date", java.time.LocalDate.now().plusYears(1).toString()))),
                body.getOrDefault("report_file_url", "local://collateral-valuation.pdf"));
    }

    @GetMapping("/collaterals/{id}/legal-checks")
    public List<Map<String,Object>> listLegalChecks(@PathVariable UUID id) {
        one(id);
        return repo.query("select * from collateral_svc.collateral_legal_checks where collateral_id=? order by checked_at desc", id);
    }

    @PutMapping("/collateral-legal-checks/{id}")
    public Map<String,Object> updateLegalCheck(@PathVariable UUID id, @RequestBody Map<String,Object> body) {
        return repo.update("collateral_svc", "collateral_legal_checks", id, body);
    }

    @DeleteMapping("/collateral-legal-checks/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void deleteLegalCheck(@PathVariable UUID id) {
        repo.delete("collateral_svc", "collateral_legal_checks", id);
    }

    @PostMapping("/collaterals/{id}/legal-check")
    @ResponseStatus(HttpStatus.CREATED)
    public Map<String,Object> legalCheck(@PathVariable UUID id, @RequestBody(required=false) Map<String,Object> body) {
        one(id);
        if (body == null) body = new HashMap<>();
        String legalStatus = String.valueOf(body.getOrDefault("legal_status", "CLEAR"));
        ValidationSupport.requireEnum("legal_status", legalStatus, "CLEAR", "FAILED");
        repo.update(SCHEMA, TABLE, id, new LinkedHashMap<>(Map.of("status", legalStatus.equals("CLEAR") ? "ACCEPTED" : "REJECTED")));
        return repo.execute("insert into collateral_svc.collateral_legal_checks(collateral_id,legal_status,registration_no,check_result,checked_by,checked_at) values (?,?,?,?,?,?) returning *",
                id,
                legalStatus,
                body.getOrDefault("registration_no", "REG-DEMO"),
                body.getOrDefault("check_result", ""),
                body.getOrDefault("checked_by", ""),
                java.sql.Timestamp.valueOf(java.time.LocalDateTime.now()));
    }
}

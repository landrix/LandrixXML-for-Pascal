<?xml version="1.0"?>
<!-- html-ascii-case-insensitive as the default collation: long lists,
     predicates on name(), growing lists; equal dates of two types -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="#all"
  default-collation="http://www.w3.org/2005/xpath-functions/collation/html-ascii-case-insensitive">
  <xsl:output method="xml" indent="no" omit-xml-declaration="yes"/>
  <xsl:variable name="codes" as="xs:string*" select="(1 to 100) ! concat('K', . * 2)"/>
  <xsl:variable name="doc"><r><id>k4</id><ID>K5</ID><Id>k200</Id></r></xsl:variable>
  <xsl:template match="/">
    <out>
      <a><xsl:value-of select="$doc/r/*[. = $codes]"/></a>
      <b><xsl:value-of select="for $s in ('k2', 'k3', 'k198') return $s = $codes"/></b>
      <c><xsl:value-of select="$doc/r/*[name() = 'id']"/></c>
      <d><xsl:value-of select="$doc/r/*[local-name(.) = ('x', 'ID')]"/></d>
      <e><xsl:value-of select="$codes[1], count(distinct-values(($codes, 'k2', 'k3')))"/></e>
      <f><xsl:value-of select="count(distinct-values((xs:dateTimeStamp('2026-01-01T00:00:00Z'),
        xs:dateTime('2026-01-01T01:00:00+01:00'), xs:gYear('0000'), xs:gYear('-0001'))))"/></f>
      <g><xsl:value-of select="fold-left(1 to 60, (), function($l, $i) {if (concat('k', $i) = $l) then $l else ($l,
        concat('K', $i), concat('k', $i))})[. = 'K7']"/></g>
    </out>
  </xsl:template>
</xsl:stylesheet>

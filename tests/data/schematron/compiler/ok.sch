<?xml version="1.0" encoding="UTF-8"?>
<schema xmlns="http://purl.oclc.org/dsdl/schematron" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
        xmlns:doc="urn:doc" schemaVersion="iso" queryBinding="xslt2">
  <title>Small   test
    rules</title>
  <doc:note>documentation is ignored</doc:note>
  <ns prefix="p" uri="urn:p"/>
  <ns prefix="f" uri="urn:f"/>
  <ns prefix="p" uri="urn:p"/>
  <let name="total" value="sum(//p:a/@n)"/>
  <xsl:function name="f:size" as="xs:string">
    <xsl:param name="n"/>
    <xsl:variable name="limit">10</xsl:variable>
    <xsl:variable name="limit-twice" select="for $limit in ($limit, $limit) return $limit"/>
    <xsl:choose>
      <xsl:when test="$n &gt; $limit">
        <xsl:variable name="big" as="xs:string" select="'big'"/>
        <xsl:sequence select="$big"/>
      </xsl:when>
      <xsl:otherwise>
        <xsl:sequence select="'small'"/>
      </xsl:otherwise>
    </xsl:choose>
  </xsl:function>
  <include href="parts/pattern.sch"/>
  <pattern id="B">
    <doc:note>ignored</doc:note>
    <let name="half" value="$total div 2"/>
    <rule context="p:r"><p>documentation of the rule</p>
      <report id="R1" flag="information" role="info" test="$total = 24">total <value-of select="$total"/>,
        half <emph>of <value-of select="$half"/></emph> in <name/></report>
      <!-- white space alone between two values: stripped, as in XSLT -->
      <report id="R2" flag="information" test="true()"><value-of select="$total"/> <value-of select="$half"/></report>
      <!-- white space around emph belongs to the text: kept -->
      <report id="R3" flag="information" test="true()"><emph>A</emph> <emph>B</emph> <value-of select="1"/></report>
      <!-- an include inside a rule stands for the element it names -->
      <include href="parts/report.sch"/>
    </rule>
  </pattern>
</schema>

<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:err="http://www.w3.org/2005/xqt-errors"
  xmlns:a="urn:acc" exclude-result-prefixes="#all">
<!-- xsl:source-document whose use-accumulators does not name every accumulator: a document
     node of its own, not the one of doc() (XSLT 3.0 18.1), so the list does not count for
     the node of doc() -->
<xsl:accumulator name="fig" as="xs:integer" initial-value="0">
  <xsl:accumulator-rule match="chap" select="0"/>
  <xsl:accumulator-rule match="fig" select="$value + 1"/>
</xsl:accumulator>
<xsl:accumulator name="a:all" initial-value="0">
  <xsl:accumulator-rule match="fig" select="$value + 1"/>
</xsl:accumulator>
<xsl:mode use-accumulators="#all"/>
<xsl:template match="/">
  <out>
    <xsl:source-document href="_accumulator.xml" use-accumulators="fig">
      <same><xsl:value-of select=". is doc('_accumulator.xml')"/></same>
      <here><xsl:try><xsl:value-of select="accumulator-after('a:all')"/><xsl:catch errors="*"><xsl:value-of select="local-name-from-QName($err:code)"/></xsl:catch></xsl:try></here>
    </xsl:source-document>
    <xsl:source-document href="_accumulator.xml" use-accumulators="#all">
      <all-same><xsl:value-of select=". is doc('_accumulator.xml')"/></all-same>
    </xsl:source-document>
    <doc><xsl:try><xsl:value-of select="doc('_accumulator.xml')/accumulator-after('a:all')"/><xsl:catch errors="*"><xsl:value-of select="local-name-from-QName($err:code)"/></xsl:catch></xsl:try></doc>
  </out>
</xsl:template>
</xsl:stylesheet>

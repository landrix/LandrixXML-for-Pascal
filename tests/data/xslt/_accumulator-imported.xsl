<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:err="http://www.w3.org/2005/xqt-errors"
  xmlns:a="urn:acc" exclude-result-prefixes="#all">
<!-- two accumulators of one name and precedence: no error, the importing module replaces them -->
<xsl:accumulator name="a:all" initial-value="0">
  <xsl:accumulator-rule match="fig" select="$value + 100"/>
</xsl:accumulator>
<xsl:accumulator name="a:all" initial-value="0">
  <xsl:accumulator-rule match="fig" select="$value + 1000"/>
</xsl:accumulator>
<xsl:accumulator name="low" initial-value="0">
  <xsl:accumulator-rule match="fig" select="$value + 2"/>
</xsl:accumulator>
</xsl:stylesheet>

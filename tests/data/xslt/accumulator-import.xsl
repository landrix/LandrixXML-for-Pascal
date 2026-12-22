<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:err="http://www.w3.org/2005/xqt-errors"
  xmlns:a="urn:acc" exclude-result-prefixes="#all">
<!-- xsl:accumulator declarations of one name (XSLT 3.0 18.2.8): the one of the highest import
     precedence counts; two of a lower precedence are no error -->
<xsl:import href="_accumulator-imported.xsl"/>
<xsl:accumulator name="a:all" initial-value="0">
  <xsl:accumulator-rule match="fig" select="$value + 1"/>
</xsl:accumulator>
<xsl:mode use-accumulators="a:all low"/>
<xsl:template match="/">
  <out all="{accumulator-after('a:all')}" low="{accumulator-after('low')}"/>
</xsl:template>
</xsl:stylesheet>

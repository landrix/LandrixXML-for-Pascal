<?xml version="1.0" encoding="UTF-8"?>
<!-- err:description of an error of fn:error, also one an accumulator keeps:
     the text as it was given, with any character -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:err="http://www.w3.org/2005/xqt-errors" exclude-result-prefixes="err">
  <xsl:output omit-xml-declaration="yes" encoding="US-ASCII"/>
  <xsl:mode use-accumulators="a"/>
  <xsl:accumulator name="a" initial-value="0">
    <xsl:accumulator-rule match="*" select="error(QName('', 'own'), '&#x3B2;&#x4E2D;&#x1F600; (2)')"/>
  </xsl:accumulator>
  <xsl:template match="/">
    <out>
      <xsl:try>
        <xsl:sequence select="error((), '&#x3B1;&#x416;&#x20AC; (1)')"/>
        <xsl:catch><direct><xsl:value-of select="$err:description"/></direct></xsl:catch>
      </xsl:try>
      <xsl:try>
        <xsl:sequence select="*/accumulator-before('a')"/>
        <xsl:catch><kept><xsl:value-of select="$err:description"/></kept></xsl:catch>
      </xsl:try>
    </out>
  </xsl:template>
</xsl:stylesheet>

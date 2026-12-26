<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="#all">
<!-- format tokens of digits of other decimal families; the first character of a
     token says how a number is written, its length the width of digits -->
<xsl:output method="text"/>
<xsl:template match="/">
  <xsl:for-each select="0, 3, 12, 1234">
    <xsl:text> </xsl:text><xsl:number value="." format="&#x661;"/>
  </xsl:for-each>
  <xsl:text>&#10;</xsl:text>
  <xsl:for-each select="0, 3, 12, 1234">
    <xsl:text> </xsl:text><xsl:number value="." format="&#x660;&#x660;&#x661;"/>
  </xsl:for-each>
  <xsl:text>&#10;</xsl:text>
  <xsl:for-each select="0, 3, 12, 1234">
    <xsl:text> </xsl:text><xsl:number value="." format="&#x665;"/>
  </xsl:for-each>
  <xsl:text>&#10;</xsl:text>
  <xsl:for-each select="0, 3, 12, 1234">
    <xsl:text> </xsl:text><xsl:number value="." format="&#x967;"/>
  </xsl:for-each>
  <xsl:text>&#10;</xsl:text>
  <xsl:for-each select="0, 3, 12, 1234">
    <xsl:text> </xsl:text><xsl:number value="." format="&#xff11;"/>
  </xsl:for-each>
  <xsl:text>&#10;</xsl:text>
  <xsl:for-each select="0, 3, 12, 1234">
    <xsl:text> </xsl:text><xsl:number value="." format="&#x661;a"/>
  </xsl:for-each>
  <xsl:text>&#10;</xsl:text>
  <xsl:number value="1, 2, 3" format="&#x661;-&#x967;)"/><xsl:text>&#10;</xsl:text>
  <xsl:number value="1234567" format="&#x661;" grouping-separator="," grouping-size="3"/><xsl:text>&#10;</xsl:text>
  <xsl:number value="3" format="&#x661;" ordinal="yes"/><xsl:text>&#10;</xsl:text>
  <xsl:for-each select="0, 3, 30">
    <xsl:number value="." format="wW"/><xsl:text> </xsl:text><xsl:number value="." format="wW" ordinal="yes"/><xsl:text>|</xsl:text>
    <xsl:number value="." format="WW"/><xsl:text> </xsl:text><xsl:number value="." format="WW" ordinal="yes"/><xsl:text>|</xsl:text>
    <xsl:number value="." format="ww"/><xsl:text> </xsl:text><xsl:number value="." format="ww" ordinal="yes"/><xsl:text>|</xsl:text>
    <xsl:number value="." format="Wa"/><xsl:text> </xsl:text><xsl:number value="." format="Wa" ordinal="yes"/><xsl:text>|</xsl:text>
    <xsl:number value="." format="w1"/><xsl:text> </xsl:text><xsl:number value="." format="w1" ordinal="yes"/><xsl:text>|</xsl:text>
    <xsl:number value="." format="b"/><xsl:text> </xsl:text><xsl:number value="." format="b" ordinal="yes"/><xsl:text>|</xsl:text>
    <xsl:number value="." format="B"/><xsl:text> </xsl:text><xsl:number value="." format="B" ordinal="yes"/><xsl:text>|</xsl:text>
    <xsl:number value="." format="z"/><xsl:text> </xsl:text><xsl:number value="." format="z" ordinal="yes"/><xsl:text>|</xsl:text>
    <xsl:number value="." format="N"/><xsl:text> </xsl:text><xsl:number value="." format="N" ordinal="yes"/><xsl:text>|</xsl:text>
    <xsl:number value="." format="ii"/><xsl:text> </xsl:text><xsl:number value="." format="ii" ordinal="yes"/><xsl:text>|</xsl:text>
    <xsl:number value="." format="II"/><xsl:text> </xsl:text><xsl:number value="." format="II" ordinal="yes"/><xsl:text>|</xsl:text>
    <xsl:number value="." format="i1"/><xsl:text> </xsl:text><xsl:number value="." format="i1" ordinal="yes"/><xsl:text>|</xsl:text>
    <xsl:number value="." format="aa"/><xsl:text> </xsl:text><xsl:number value="." format="aa" ordinal="yes"/><xsl:text>|</xsl:text>
    <xsl:number value="." format="AA"/><xsl:text> </xsl:text><xsl:number value="." format="AA" ordinal="yes"/><xsl:text>|</xsl:text>
    <xsl:number value="." format="ab"/><xsl:text> </xsl:text><xsl:number value="." format="ab" ordinal="yes"/><xsl:text>|</xsl:text>
    <xsl:number value="." format="a1"/><xsl:text> </xsl:text><xsl:number value="." format="a1" ordinal="yes"/><xsl:text>|</xsl:text>
    <xsl:number value="." format="x"/><xsl:text> </xsl:text><xsl:number value="." format="x" ordinal="yes"/><xsl:text>|</xsl:text>
    <xsl:number value="." format="X"/><xsl:text> </xsl:text><xsl:number value="." format="X" ordinal="yes"/><xsl:text>|</xsl:text>
    <xsl:number value="." format="1a"/><xsl:text> </xsl:text><xsl:number value="." format="1a" ordinal="yes"/><xsl:text>|</xsl:text>
    <xsl:number value="." format="0a"/><xsl:text> </xsl:text><xsl:number value="." format="0a" ordinal="yes"/><xsl:text>|</xsl:text>
    <xsl:number value="." format="01a"/><xsl:text> </xsl:text><xsl:number value="." format="01a" ordinal="yes"/><xsl:text>|</xsl:text>
    <xsl:number value="." format="000x"/><xsl:text> </xsl:text><xsl:number value="." format="000x" ordinal="yes"/><xsl:text>|</xsl:text>
    <xsl:number value="." format="2"/><xsl:text> </xsl:text><xsl:number value="." format="2" ordinal="yes"/><xsl:text>|</xsl:text>
    <xsl:number value="." format="5"/><xsl:text> </xsl:text><xsl:number value="." format="5" ordinal="yes"/><xsl:text>|</xsl:text>
    <xsl:text>&#10;</xsl:text>
  </xsl:for-each>
  <xsl:number value="3" format="ii" letter-value="alphabetic"/>
  <xsl:number value="1, 12" format="1&#xBA;-01&#xAA;."/>
</xsl:template>
</xsl:stylesheet>

<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:err="http://www.w3.org/2005/xqt-errors"
  xmlns:a="urn:acc" exclude-result-prefixes="#all">
<!-- the trees an accumulator is applicable to (XSLT 3.0 18.2.2): not the source document
     without xsl:mode use-accumulators (XTDE3362); a temporary tree, a tree without a document node
     and a document of doc(); a document of xsl:source-document by its use-accumulators -->
<xsl:accumulator name="fig" as="xs:integer" initial-value="0">
  <xsl:accumulator-rule match="chap" select="0"/>
  <xsl:accumulator-rule match="fig" select="$value + 1"/>
</xsl:accumulator>
<xsl:accumulator name="a:all" initial-value="0">
  <xsl:accumulator-rule match="fig" select="$value + 1"/>
</xsl:accumulator>
<xsl:variable name="t"><doc><fig/><fig/><chap><fig/></chap></doc></xsl:variable>
<xsl:template match="/">
  <xsl:variable name="e" as="element()"><doc><fig/><chap/><fig/></doc></xsl:variable>
  <out>
    <source><xsl:try><xsl:value-of select="accumulator-after('fig')"/><xsl:catch errors="*"><xsl:value-of select="local-name-from-QName($err:code)"/></xsl:catch></xsl:try></source>
    <tree><xsl:value-of select="$t/accumulator-after('a:all'), $t/doc/fig[2]/accumulator-before('fig')"/></tree>
    <element><xsl:value-of select="$e/accumulator-before('a:all'), $e/accumulator-after('a:all'),
      $e/fig[2]/accumulator-before('fig')"/></element>
    <doc><xsl:value-of select="doc('_accumulator.xml')/accumulator-after('a:all')"/></doc>
    <xsl:source-document href="_accumulator.xml">
      <none><xsl:try><xsl:value-of select="accumulator-after('fig')"/><xsl:catch errors="*"><xsl:value-of select="local-name-from-QName($err:code)"/></xsl:catch></xsl:try></none>
    </xsl:source-document>
    <xsl:source-document href="_accumulator.xml" use-accumulators="  fig ">
      <one><xsl:try><xsl:value-of select="accumulator-after('fig')"/><xsl:catch errors="*"><xsl:value-of select="local-name-from-QName($err:code)"/></xsl:catch></xsl:try> <xsl:try><xsl:value-of select="accumulator-after('a:all')"/><xsl:catch errors="*"><xsl:value-of select="local-name-from-QName($err:code)"/></xsl:catch></xsl:try></one>
    </xsl:source-document>
    <xsl:source-document href="_accumulator.xml" use-accumulators="#all">
      <all><xsl:value-of select="accumulator-after('fig'), accumulator-after('a:all')"/></all>
    </xsl:source-document>
    <xsl:source-document href="_accumulator.xml" use-accumulators="Q{urn:acc}all fig">
      <both><xsl:value-of select="accumulator-after('fig'), accumulator-after('a:all')"/></both>
    </xsl:source-document>
  </out>
</xsl:template>
</xsl:stylesheet>

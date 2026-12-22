<xsl:package name="urn:accumulator-main" package-version="1.0" version="3.0"
  xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema"
  xmlns:err="http://www.w3.org/2005/xqt-errors" xmlns:p="urn:acc-package" exclude-result-prefixes="#all">
<!-- accumulators in packages (XSLT 3.0 18.2.8): each package has its own, also of the same
     name; one of a used package is not known in the using one (XTDE3340) -->
<xsl:use-package name="urn:accumulator-library" package-version="1.0"/>
<xsl:accumulator name="count" initial-value="0">
  <xsl:accumulator-rule match="*" select="$value - 1"/>
</xsl:accumulator>
<xsl:variable name="data"><e>x</e><x>y</x><g>z</g></xsl:variable>
<xsl:mode/>
<xsl:template match="/">
  <out>
    <mine><xsl:value-of select="$data/accumulator-after('count')"/></mine>
    <used><xsl:value-of select="p:count($data)"/></used>
    <other><xsl:try><xsl:value-of select="$data/accumulator-after('own')"/><xsl:catch errors="*"><xsl:value-of select="local-name-from-QName($err:code)"/></xsl:catch></xsl:try></other>
  </out>
</xsl:template>
</xsl:package>

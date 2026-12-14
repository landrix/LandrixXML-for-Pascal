<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- json-doc and unparsed-text-lines read through the resolver, relative
     to the stylesheet; json-doc takes the options of parse-json -->
<xsl:output method="text"/>
<xsl:template match="/">
<xsl:value-of select="json-doc('_json.json')?a?*"/>|<xsl:value-of
  select="json-doc('_json.json')?b?c, json-doc('_json.json', map{'duplicates':'use-last'})?b"/>|<xsl:value-of
  select="count(unparsed-text-lines('_text.txt')), unparsed-text-lines('_text.txt', 'utf-8')[1]"/>|<xsl:value-of
  select="count(json-doc(())), function-available('json-doc', 2), function-available('unparsed-text-lines', 1)"/>|<xsl:value-of
  select="unparsed-text-available('_json.json'), json-doc#1('_json.json')?b?c"/>
</xsl:template>
</xsl:stylesheet>
